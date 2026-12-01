-- Owner-tested tender completion reconciliation.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.tenders, public.bids, public.milestones, public.transactions, public.audit_log, public.news_feed IN SHARE ROW EXCLUSIVE MODE;
DO $preflight$
BEGIN
    IF md5(pg_get_functiondef('public.complete_tender_if_ready(uuid,uuid)'::regprocedure)) <> 'd4bc34b08677388412d6c1e6a02001ff'
       OR md5(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure)) <> '4face14d6869c9f8e4254766e7726ad3'
       OR md5(pg_get_functiondef('public.assert_milestone_evidence_safe(public.milestones)'::regprocedure)) <> '1223bee009c7b10550d8a65ef0b9c5f2'
    THEN RAISE EXCEPTION 'Unexpected financial function version'; END IF;
END;
$preflight$;
CREATE TEMP TABLE step117_table_baseline (relation_name text PRIMARY KEY,data_checksum text) ON COMMIT DROP;
DO $baseline$
DECLARE v_table text; v_checksum text;
BEGIN
    FOREACH v_table IN ARRAY ARRAY['tenders','bids','milestones','transactions','audit_log','news_feed'] LOOP
        EXECUTE format('SELECT md5(coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text,''[]'')) FROM public.%I t',v_table) INTO v_checksum;
        INSERT INTO step117_table_baseline VALUES(v_table,v_checksum);
    END LOOP;
END;
$baseline$;
CREATE TEMP TABLE step117_function_baseline ON COMMIT DROP AS
SELECT p.oid AS function_oid,p.proacl AS function_acl,p.proowner AS function_owner,p.prosecdef AS security_definer,p.proconfig AS function_configuration,p.provolatile AS volatility
FROM pg_proc p WHERE p.oid='public.complete_tender_if_ready(uuid,uuid)'::regprocedure;
DO $patch$
DECLARE
    v_definition text;
    v_original text := E'  update public.tenders\n' || E'  set status = ''completed''';
    v_replacement text :=
        $guard$
  -- Validate the awarded bid relationship.

  if v_awarded_bid.tender_id is distinct from v_tender.id
     or v_awarded_bid.status is distinct from 'awarded'
     or v_awarded_bid.amount is null
     or v_awarded_bid.amount <= 0
     or v_awarded_bid.amount >= 'Infinity'::numeric
  then
    return jsonb_build_object(
      'success', true,
      'completed', false,
      'reason', 'Awarded bid financial relationship is invalid'
    );
  end if;


  -- Every milestone must have exactly one active payment,
  -- and that payment must be a valid released transaction.

  if exists (
    select 1
    from public.milestones m
    where m.tender_id = p_tender_id
      and (
        (
          select count(*)
          from public.transactions tr
          where tr.milestone_id = m.id
            and tr.status <> 'reversed'
        ) <> 1

        or not exists (
          select 1
          from public.transactions tr
          where tr.milestone_id = m.id
            and tr.status = 'released'
            and tr.tender_id = p_tender_id
            and tr.sponsor_company_id =
                v_tender.sponsor_company_id
            and tr.payee_company_id =
                v_awarded_bid.bidder_company_id
            and tr.amount = m.amount
            and tr.amount > 0
            and tr.amount < 'Infinity'::numeric
            and tr.approved_by is not null
            and tr.released_at is not null
        )
      )
  ) then
    return jsonb_build_object(
      'success', true,
      'completed', false,
      'reason', 'Released payments do not reconcile with milestones'
    );
  end if;


  -- Reject active transactions assigned to this tender
  -- that do not belong to one of its milestones.

  if exists (
    select 1
    from public.transactions tr
    left join public.milestones m
      on m.id = tr.milestone_id
    where tr.tender_id = p_tender_id
      and tr.status <> 'reversed'
      and (
        m.id is null
        or m.tender_id is distinct from p_tender_id
        or tr.status is distinct from 'released'
      )
  ) then
    return jsonb_build_object(
      'success', true,
      'completed', false,
      'reason', 'Unexpected active tender transactions'
    );
  end if;


  -- Reconcile the complete released payment total.

  if (
    select coalesce(sum(tr.amount), 0)
    from public.transactions tr
    where tr.tender_id = p_tender_id
      and tr.status = 'released'
  ) is distinct from v_awarded_bid.amount
  then
    return jsonb_build_object(
      'success', true,
      'completed', false,
      'reason', 'Released total does not match awarded amount'
    );
  end if;


  update public.tenders
  set status = 'completed'$guard$;
BEGIN
    v_definition := replace(pg_get_functiondef('public.complete_tender_if_ready(uuid,uuid)'::regprocedure),E'\r\n',E'\n');
    IF length(v_definition)-length(replace(v_definition,v_original,''))<>length(v_original)
    THEN RAISE EXCEPTION 'Unexpected completion patch insertion point'; END IF;
    EXECUTE replace(v_definition,v_original,v_replacement);
END;
$patch$;
DO $verify$
DECLARE v_role text; v_baseline record; v_checksum text;
BEGIN
    IF md5(pg_get_functiondef('public.complete_tender_if_ready(uuid,uuid)'::regprocedure)) <> '62324f336dbb12fd76bd0fee194af98e'
       OR md5(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure)) <> '4face14d6869c9f8e4254766e7726ad3'
    THEN RAISE EXCEPTION 'Unexpected installed financial function checksum'; END IF;
    IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.complete_tender_if_ready(uuid,uuid)'::regprocedure AND p.prosecdef AND p.proconfig @> ARRAY['search_path=""'] AND pg_get_userbyid(p.proowner)='postgres')
    THEN RAISE EXCEPTION 'Completion configuration invalid'; END IF;
    IF EXISTS(SELECT 1 FROM step117_function_baseline b JOIN pg_proc p ON p.oid=b.function_oid WHERE p.proacl IS DISTINCT FROM b.function_acl OR p.proowner IS DISTINCT FROM b.function_owner OR p.prosecdef IS DISTINCT FROM b.security_definer OR p.proconfig IS DISTINCT FROM b.function_configuration OR p.provolatile IS DISTINCT FROM b.volatility)
    THEN RAISE EXCEPTION 'Unexpected completion function property change'; END IF;
    IF has_function_privilege('anon','public.complete_tender_if_ready(uuid,uuid)','EXECUTE')
       OR has_function_privilege('anon','public.release_milestone_payment(uuid)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.complete_tender_if_ready(uuid,uuid)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.release_milestone_payment(uuid)','EXECUTE')
    THEN RAISE EXCEPTION 'Unexpected financial RPC permissions'; END IF;
    FOREACH v_role IN ARRAY ARRAY['anon','authenticated'] LOOP
        IF has_any_column_privilege(v_role,'public.transactions','INSERT') OR has_any_column_privilege(v_role,'public.transactions','UPDATE') OR has_table_privilege(v_role,'public.transactions','DELETE') OR has_table_privilege(v_role,'public.transactions','TRUNCATE')
        THEN RAISE EXCEPTION 'Unsafe direct transaction permissions: %',v_role; END IF;
    END LOOP;
    IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.transactions'::regclass AND relrowsecurity)
       OR NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.transactions'::regclass AND conname='transactions_positive_finite_amount_check' AND convalidated)
    THEN RAISE EXCEPTION 'Transaction protection missing'; END IF;
    FOR v_baseline IN SELECT * FROM step117_table_baseline LOOP
        EXECUTE format('SELECT md5(coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text,''[]'')) FROM public.%I t',v_baseline.relation_name) INTO v_checksum;
        IF v_checksum IS DISTINCT FROM v_baseline.data_checksum THEN RAISE EXCEPTION 'Original records changed in %',v_baseline.relation_name; END IF;
    END LOOP;
END;
$verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
