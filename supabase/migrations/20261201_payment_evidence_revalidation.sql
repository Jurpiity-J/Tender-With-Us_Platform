-- Owner-tested shared evidence validator and payment-time revalidation.
-- Requires the existing activated evidence workflow. No financial DML.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.milestones, public.documents, public.transactions, public.audit_log, public.news_feed IN SHARE ROW EXCLUSIVE MODE;

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure)) <> 'e7efa5100beb3f4206291af54d49153a'
       OR md5(pg_get_functiondef('public.enforce_milestone_evidence_verification()'::regprocedure)) <> '218e447544e3f3f926d3bba322c120ba'
       OR md5(pg_get_functiondef('public.review_milestone_evidence(uuid,text,text)'::regprocedure)) <> 'f9ac90e34e0f540d945f9a44d3f37858'
    THEN RAISE EXCEPTION 'Unexpected evidence or payment dependency'; END IF;
    IF to_regprocedure('public.assert_milestone_evidence_safe(public.milestones)') IS NOT NULL
    THEN RAISE EXCEPTION 'Evidence validation helper already exists'; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.milestones'::regclass AND tgfoid='public.enforce_milestone_evidence_verification()'::regprocedure AND tgname='enforce_milestone_evidence_verification_trigger' AND tgenabled IN ('O','A') AND NOT tgisinternal)
    THEN RAISE EXCEPTION 'Existing verification trigger missing'; END IF;
END;
$preflight$;

DO $helper$
DECLARE
    v_body text;
    v_old_gate text :=
        E'    IF NEW.status IS DISTINCT FROM ''verified''\n'
        || E'       OR OLD.status IS NOT DISTINCT FROM NEW.status\n'
        || E'    THEN\n'
        || E'        RETURN NEW;\n'
        || E'    END IF;';
BEGIN
    SELECT prosrc INTO STRICT v_body FROM pg_proc WHERE oid='public.enforce_milestone_evidence_verification()'::regprocedure;
    v_body := replace(v_body, E'\r\n', E'\n');
    IF length(v_body)-length(replace(v_body,v_old_gate,'')) <> length(v_old_gate)
    THEN RAISE EXCEPTION 'Unexpected validation gate structure'; END IF;
    v_body := replace(v_body,v_old_gate,'');
    v_body := replace(v_body,'NEW.','p_milestone.');
    IF length(v_body)-length(replace(v_body,'RETURN NEW;','')) <> 2*length('RETURN NEW;')
    THEN RAISE EXCEPTION 'Unexpected validation return structure'; END IF;
    v_body := replace(v_body,'RETURN NEW;','RETURN;');
    IF strpos(v_body,'OLD.')>0 OR strpos(v_body,'NEW.')>0
    THEN RAISE EXCEPTION 'Unexpected remaining trigger references'; END IF;
    EXECUTE format(
        'CREATE FUNCTION
         public.assert_milestone_evidence_safe(
             p_milestone public.milestones
         )
         RETURNS void
         LANGUAGE plpgsql
         SECURITY DEFINER
         SET search_path = ''''
         AS %L',
        v_body
    );
END;
$helper$;

REVOKE EXECUTE ON FUNCTION public.assert_milestone_evidence_safe(public.milestones) FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION
    public.enforce_milestone_evidence_verification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN

    IF NEW.status IS DISTINCT FROM 'verified'
       OR OLD.status IS NOT DISTINCT FROM NEW.status
    THEN
        RETURN NEW;
    END IF;

    PERFORM public.assert_milestone_evidence_safe(
        NEW::public.milestones
    );

    RETURN NEW;

END;
$function$;

REVOKE EXECUTE ON FUNCTION public.enforce_milestone_evidence_verification() FROM PUBLIC, anon, authenticated, service_role;

DO $payment_patch$
DECLARE
    v_definition text;
    v_old_declaration text := 'v_milestone record;';
    v_new_declaration text := 'v_milestone public.milestones%ROWTYPE;';
    v_original text := E'  select name\n' || E'  into v_payee_company_name';
    v_replacement text :=
        $guard$
  -- Revalidate evidence immediately before payment release.

  perform public.assert_milestone_evidence_safe(
    v_milestone
  );

  select name
  into v_payee_company_name$guard$;
BEGIN
    v_definition := pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure);
    v_definition := replace(v_definition,E'\r\n',E'\n');
    IF length(v_definition)-length(replace(v_definition,v_old_declaration,''))<>length(v_old_declaration)
    THEN RAISE EXCEPTION 'Unexpected milestone declaration'; END IF;
    IF length(v_definition)-length(replace(v_definition,v_original,''))<>length(v_original)
    THEN RAISE EXCEPTION 'Unexpected payment validation insertion point'; END IF;
    v_definition := replace(v_definition,v_old_declaration,v_new_declaration);
    v_definition := replace(v_definition,v_original,v_replacement);
    EXECUTE v_definition;
END;
$payment_patch$;

REVOKE EXECUTE ON FUNCTION public.release_milestone_payment(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.release_milestone_payment(uuid) TO authenticated;

DO $verify$
DECLARE v_role text;
BEGIN
    IF md5(pg_get_functiondef('public.assert_milestone_evidence_safe(public.milestones)'::regprocedure)) <> '1223bee009c7b10550d8a65ef0b9c5f2'
       OR md5(pg_get_functiondef('public.enforce_milestone_evidence_verification()'::regprocedure)) <> '842f82bfbce3e3078a2de263037162ac'
       OR md5(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure)) <> '2c9718ef64c67919e0612469480ea6e8'
    THEN RAISE EXCEPTION 'Installed definitions differ from tested checksums'; END IF;
    FOREACH v_role IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF has_function_privilege(v_role,'public.assert_milestone_evidence_safe(public.milestones)','EXECUTE')
           OR has_function_privilege(v_role,'public.enforce_milestone_evidence_verification()','EXECUTE')
        THEN RAISE EXCEPTION 'Unsafe internal execution: %',v_role; END IF;
    END LOOP;
    IF has_function_privilege('anon','public.release_milestone_payment(uuid)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.release_milestone_payment(uuid)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.review_milestone_evidence(uuid,text,text)','EXECUTE')
    THEN RAISE EXCEPTION 'Unexpected RPC permissions'; END IF;
    IF (SELECT count(*) FROM pg_proc WHERE oid IN ('public.assert_milestone_evidence_safe(public.milestones)'::regprocedure,'public.enforce_milestone_evidence_verification()'::regprocedure) AND prosecdef AND proconfig @> ARRAY['search_path=""']) <> 2
    THEN RAISE EXCEPTION 'Internal function configuration invalid'; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.milestones'::regclass AND tgfoid='public.enforce_milestone_evidence_verification()'::regprocedure AND tgname='enforce_milestone_evidence_verification_trigger' AND tgenabled IN ('O','A') AND NOT tgisinternal)
    THEN RAISE EXCEPTION 'Verification trigger unavailable'; END IF;
    IF EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.transactions'::regclass AND tgname='aaa_step100_stop_payment')
    THEN RAISE EXCEPTION 'Unexpected test trigger'; END IF;
END;
$verify$;
NOTIFY pgrst, 'reload schema';
COMMIT;
