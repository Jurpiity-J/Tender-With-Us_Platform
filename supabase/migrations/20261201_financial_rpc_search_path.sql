-- Owner-tested financial RPC search-path hardening.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.transactions, public.milestones, public.tenders, public.audit_log, public.news_feed IN SHARE ROW EXCLUSIVE MODE;
DO $preflight$
BEGIN
    IF md5(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure)) <> '2c9718ef64c67919e0612469480ea6e8'
       OR md5(pg_get_functiondef('public.complete_tender_if_ready(uuid,uuid)'::regprocedure)) <> '59e5112b6420aaed0c9871c504358ffd'
       OR md5(pg_get_functiondef('public.assert_milestone_evidence_safe(public.milestones)'::regprocedure)) <> '1223bee009c7b10550d8a65ef0b9c5f2'
    THEN RAISE EXCEPTION 'Unexpected financial function version'; END IF;
    IF EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.transactions'::regclass AND tgname='aaa_step108_stop_payment')
    THEN RAISE EXCEPTION 'Temporary payment trigger still installed'; END IF;
END;
$preflight$;

CREATE TEMP TABLE step109_baseline ON COMMIT DROP AS
SELECT
    (SELECT md5(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text) FROM public.transactions t) AS transactions_checksum,
    (SELECT md5(jsonb_agg(to_jsonb(m) ORDER BY m.id)::text) FROM public.milestones m) AS milestones_checksum,
    (SELECT md5(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text) FROM public.tenders t) AS tenders_checksum,
    (SELECT count(*) FROM public.audit_log) AS audit_events,
    (SELECT count(*) FROM public.news_feed) AS news_events,
    (SELECT count(*) FROM public.transactions WHERE status='released') AS released_transactions,
    (SELECT sum(amount) FROM public.transactions WHERE status='released') AS released_amount,
    has_function_privilege('service_role','public.release_milestone_payment(uuid)','EXECUTE') AS service_role_payment_allowed,
    has_function_privilege('service_role','public.complete_tender_if_ready(uuid,uuid)','EXECUTE') AS service_role_completion_allowed;

DO $payment_patch$
DECLARE v_definition text; v_patch record; v_matches integer;
BEGIN
    v_definition := replace(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure), E'\r\n', E'\n');
    FOR v_patch IN SELECT * FROM (VALUES
        ('v_actor_role app_role;', 'v_actor_role public.app_role;', 1),
        ('v_actor_company_status company_status;', 'v_actor_company_status public.company_status;', 1),
        ('from profiles','from public.profiles',1),
        ('left join companies','left join public.companies',1),
        ('from transactions','from public.transactions',1),
        ('from tenders','from public.tenders',1),
        ('from milestones','from public.milestones',1),
        ('from bids','from public.bids',1),
        ('from companies','from public.companies',1),
        ('update transactions','update public.transactions',1),
        ('update milestones','update public.milestones',1),
        ('insert into audit_log','insert into public.audit_log',1),
        ('insert into news_feed','insert into public.news_feed',1)
    ) AS patches(original_text,replacement_text,expected_matches)
    LOOP
        v_matches := (length(v_definition)-length(replace(v_definition,v_patch.original_text,'')))/length(v_patch.original_text);
        IF v_matches <> v_patch.expected_matches THEN RAISE EXCEPTION 'Unexpected payment patch match count for %: %',v_patch.original_text,v_matches; END IF;
        v_definition := replace(v_definition,v_patch.original_text,v_patch.replacement_text);
    END LOOP;
    EXECUTE v_definition;
END;
$payment_patch$;
ALTER FUNCTION public.release_milestone_payment(uuid) SET search_path = '';

DO $completion_patch$
DECLARE v_definition text; v_patch record; v_matches integer;
BEGIN
    v_definition := replace(pg_get_functiondef('public.complete_tender_if_ready(uuid,uuid)'::regprocedure), E'\r\n', E'\n');
    FOR v_patch IN SELECT * FROM (VALUES
        ('from tenders','from public.tenders',1),
        ('from bids','from public.bids',1),
        ('from milestones','from public.milestones',1),
        ('update tenders','update public.tenders',1),
        ('insert into audit_log','insert into public.audit_log',1),
        ('insert into news_feed','insert into public.news_feed',1)
    ) AS patches(original_text,replacement_text,expected_matches)
    LOOP
        v_matches := (length(v_definition)-length(replace(v_definition,v_patch.original_text,'')))/length(v_patch.original_text);
        IF v_matches <> v_patch.expected_matches THEN RAISE EXCEPTION 'Unexpected completion patch match count for %: %',v_patch.original_text,v_matches; END IF;
        v_definition := replace(v_definition,v_patch.original_text,v_patch.replacement_text);
    END LOOP;
    EXECUTE v_definition;
END;
$completion_patch$;
ALTER FUNCTION public.complete_tender_if_ready(uuid,uuid) SET search_path = '';
REVOKE EXECUTE ON FUNCTION public.release_milestone_payment(uuid), public.complete_tender_if_ready(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.release_milestone_payment(uuid), public.complete_tender_if_ready(uuid,uuid) TO authenticated;

DO $verify$
DECLARE v_baseline record; v_role text;
BEGIN
    SELECT * INTO STRICT v_baseline FROM step109_baseline;
    IF md5(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure)) <> '4face14d6869c9f8e4254766e7726ad3'
       OR md5(pg_get_functiondef('public.complete_tender_if_ready(uuid,uuid)'::regprocedure)) <> 'd4bc34b08677388412d6c1e6a02001ff'
    THEN RAISE EXCEPTION 'Installed financial functions differ from tested definitions'; END IF;
    IF (SELECT count(*) FROM pg_proc WHERE oid IN ('public.release_milestone_payment(uuid)'::regprocedure,'public.complete_tender_if_ready(uuid,uuid)'::regprocedure) AND prosecdef AND proconfig @> ARRAY['search_path=""'] AND pg_get_userbyid(proowner)='postgres') <> 2
    THEN RAISE EXCEPTION 'Financial function configuration invalid'; END IF;
    IF has_function_privilege('anon','public.release_milestone_payment(uuid)','EXECUTE')
       OR has_function_privilege('anon','public.complete_tender_if_ready(uuid,uuid)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.release_milestone_payment(uuid)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.complete_tender_if_ready(uuid,uuid)','EXECUTE')
       OR has_function_privilege('service_role','public.release_milestone_payment(uuid)','EXECUTE') IS DISTINCT FROM v_baseline.service_role_payment_allowed
       OR has_function_privilege('service_role','public.complete_tender_if_ready(uuid,uuid)','EXECUTE') IS DISTINCT FROM v_baseline.service_role_completion_allowed
    THEN RAISE EXCEPTION 'Unexpected financial RPC permissions'; END IF;
    FOREACH v_role IN ARRAY ARRAY['anon','authenticated'] LOOP
        IF has_any_column_privilege(v_role,'public.transactions','INSERT') OR has_any_column_privilege(v_role,'public.transactions','UPDATE')
           OR has_table_privilege(v_role,'public.transactions','DELETE') OR has_table_privilege(v_role,'public.transactions','TRUNCATE')
        THEN RAISE EXCEPTION 'Unsafe direct transaction permissions: %',v_role; END IF;
    END LOOP;
    IF strpos(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure),'perform public.assert_milestone_evidence_safe')=0
    THEN RAISE EXCEPTION 'Payment evidence validation missing'; END IF;
    IF (SELECT md5(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text) FROM public.transactions t) IS DISTINCT FROM v_baseline.transactions_checksum
       OR (SELECT md5(jsonb_agg(to_jsonb(m) ORDER BY m.id)::text) FROM public.milestones m) IS DISTINCT FROM v_baseline.milestones_checksum
       OR (SELECT md5(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text) FROM public.tenders t) IS DISTINCT FROM v_baseline.tenders_checksum
       OR (SELECT count(*) FROM public.audit_log)<>v_baseline.audit_events
       OR (SELECT count(*) FROM public.news_feed)<>v_baseline.news_events
       OR (SELECT count(*) FROM public.transactions WHERE status='released') IS DISTINCT FROM v_baseline.released_transactions
       OR (SELECT sum(amount) FROM public.transactions WHERE status='released') IS DISTINCT FROM v_baseline.released_amount
    THEN RAISE EXCEPTION 'Original financial or tender records changed'; END IF;
END;
$verify$;
NOTIFY pgrst, 'reload schema';
COMMIT;
