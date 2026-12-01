-- Owner-tested transaction privilege and positive finite amount hardening.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.transactions IN SHARE ROW EXCLUSIVE MODE;
DO $preflight$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_class WHERE oid='public.transactions'::regclass AND relrowsecurity)
    THEN RAISE EXCEPTION 'Transaction RLS is disabled'; END IF;
    IF md5(pg_get_functiondef('public.release_milestone_payment(uuid)'::regprocedure)) <> '2c9718ef64c67919e0612469480ea6e8'
       OR md5(pg_get_functiondef('public.review_milestone_evidence(uuid,text,text)'::regprocedure)) <> 'f9ac90e34e0f540d945f9a44d3f37858'
    THEN RAISE EXCEPTION 'Unexpected financial RPC version'; END IF;
    IF EXISTS (SELECT 1 FROM public.transactions WHERE amount IS NULL OR amount<=0 OR amount>='Infinity'::numeric)
    THEN RAISE EXCEPTION 'Existing invalid transaction amounts found'; END IF;
    IF EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.transactions'::regclass AND conname='transactions_positive_finite_amount_check')
    THEN RAISE EXCEPTION 'Transaction amount constraint already exists'; END IF;
END;
$preflight$;
CREATE TEMP TABLE step105_baseline ON COMMIT DROP AS
SELECT count(*) AS total_transactions,
       count(*) FILTER (WHERE status='pending') AS pending_transactions,
       count(*) FILTER (WHERE status='released') AS released_transactions,
       sum(amount) FILTER (WHERE status='released') AS released_amount,
       md5(coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text,'[]')) AS transaction_checksum
FROM public.transactions t;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLE public.transactions FROM PUBLIC, anon, authenticated;
DO $revoke$
DECLARE v_columns text;
BEGIN
    SELECT string_agg(quote_ident(attname),', ' ORDER BY attnum) INTO v_columns
    FROM pg_attribute WHERE attrelid='public.transactions'::regclass AND attnum>0 AND NOT attisdropped;
    EXECUTE format('REVOKE INSERT (%s), UPDATE (%s) ON TABLE public.transactions FROM PUBLIC, anon, authenticated',v_columns,v_columns);
END;
$revoke$;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_positive_finite_amount_check
CHECK (amount IS NOT NULL AND amount>0 AND amount<'Infinity'::numeric);
DO $verify$
DECLARE v_role text;
BEGIN
    FOREACH v_role IN ARRAY ARRAY['anon','authenticated'] LOOP
        IF has_any_column_privilege(v_role,'public.transactions','INSERT')
           OR has_any_column_privilege(v_role,'public.transactions','UPDATE')
           OR has_table_privilege(v_role,'public.transactions','DELETE')
           OR has_table_privilege(v_role,'public.transactions','TRUNCATE')
        THEN RAISE EXCEPTION 'Unsafe transaction permissions: %',v_role; END IF;
    END LOOP;
    IF NOT has_table_privilege('authenticated','public.transactions','SELECT')
       OR NOT has_function_privilege('authenticated','public.release_milestone_payment(uuid)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.review_milestone_evidence(uuid,text,text)','EXECUTE')
       OR has_function_privilege('anon','public.release_milestone_payment(uuid)','EXECUTE')
    THEN RAISE EXCEPTION 'Unexpected financial access permissions'; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.transactions'::regclass AND conname='transactions_positive_finite_amount_check' AND contype='c' AND convalidated)
       OR NOT EXISTS (SELECT 1 FROM pg_class WHERE oid='public.transactions'::regclass AND relrowsecurity)
       OR NOT EXISTS (SELECT 1 FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid WHERE i.indrelid='public.transactions'::regclass AND c.relname='transactions_one_active_payment_per_milestone' AND i.indisunique AND i.indisvalid AND i.indisready)
    THEN RAISE EXCEPTION 'Required financial constraints or RLS missing'; END IF;
END;
$verify$;
DO $preservation$
DECLARE v_baseline record;
BEGIN
    SELECT * INTO STRICT v_baseline FROM step105_baseline;
    IF (SELECT count(*) FROM public.transactions) IS DISTINCT FROM v_baseline.total_transactions
       OR (SELECT count(*) FROM public.transactions WHERE status='pending') IS DISTINCT FROM v_baseline.pending_transactions
       OR (SELECT count(*) FROM public.transactions WHERE status='released') IS DISTINCT FROM v_baseline.released_transactions
       OR (SELECT sum(amount) FROM public.transactions WHERE status='released') IS DISTINCT FROM v_baseline.released_amount
       OR (SELECT md5(coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text,'[]')) FROM public.transactions t) IS DISTINCT FROM v_baseline.transaction_checksum
    THEN RAISE EXCEPTION 'Financial records changed'; END IF;
END;
$preservation$;
NOTIFY pgrst, 'reload schema';
COMMIT;
