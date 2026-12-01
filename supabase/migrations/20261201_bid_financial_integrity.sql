-- Owner-tested direct bid write restrictions and positive finite amount constraint.
BEGIN;
SET LOCAL lock_timeout = '5s';

REVOKE INSERT, UPDATE, DELETE
ON TABLE public.bids FROM PUBLIC, anon, authenticated;

DO $revoke$
DECLARE
    v_columns text;
BEGIN
    SELECT string_agg(quote_ident(attname), ', ' ORDER BY attnum)
    INTO v_columns
    FROM pg_attribute
    WHERE attrelid = 'public.bids'::regclass
      AND attnum > 0 AND NOT attisdropped;
    EXECUTE format(
        'REVOKE INSERT (%s), UPDATE (%s)
         ON TABLE public.bids
         FROM PUBLIC, anon, authenticated',
        v_columns, v_columns
    );
END;
$revoke$;

GRANT INSERT (
    tender_id, bidder_company_id, submitted_by,
    amount, proposal_summary, status
)
ON public.bids TO authenticated;

GRANT UPDATE (amount, proposal_summary)
ON public.bids TO authenticated;

ALTER TABLE public.bids
ADD CONSTRAINT bids_positive_finite_amount_check
CHECK (amount > 0 AND amount < 'Infinity'::numeric);

DROP POLICY IF EXISTS restrict_direct_bid_submission ON public.bids;
CREATE POLICY restrict_direct_bid_submission
ON public.bids AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK (
    auth.uid() IS NOT NULL
    AND public.current_user_role() = 'bidder'
    AND submitted_by = auth.uid()
    AND bidder_company_id = public.current_user_company_id()
    AND status = 'submitted'
    AND amount > 0
    AND amount < 'Infinity'::numeric
    AND length(trim(proposal_summary)) > 0
    AND updated_at IS NULL
    AND EXISTS (
        SELECT 1 FROM public.companies c
        WHERE c.id = bids.bidder_company_id AND c.status = 'verified'
    )
    AND EXISTS (
        SELECT 1 FROM public.tenders t
        WHERE t.id = bids.tender_id
          AND t.status = 'published'
          AND t.awarded_bid_id IS NULL
          AND t.submission_deadline > now()
    )
);

DROP POLICY IF EXISTS restrict_direct_bid_editing ON public.bids;
CREATE POLICY restrict_direct_bid_editing
ON public.bids AS RESTRICTIVE FOR UPDATE TO authenticated
USING (
    auth.uid() IS NOT NULL
    AND public.current_user_role() = 'bidder'
    AND submitted_by = auth.uid()
    AND bidder_company_id = public.current_user_company_id()
    AND status = 'submitted'
    AND EXISTS (
        SELECT 1 FROM public.companies c
        WHERE c.id = bids.bidder_company_id AND c.status = 'verified'
    )
    AND EXISTS (
        SELECT 1 FROM public.tenders t
        WHERE t.id = bids.tender_id
          AND t.status = 'published'
          AND t.awarded_bid_id IS NULL
          AND t.submission_deadline > now()
    )
)
WITH CHECK (
    auth.uid() IS NOT NULL
    AND public.current_user_role() = 'bidder'
    AND submitted_by = auth.uid()
    AND bidder_company_id = public.current_user_company_id()
    AND status = 'submitted'
    AND amount > 0
    AND amount < 'Infinity'::numeric
    AND length(trim(proposal_summary)) > 0
    AND EXISTS (
        SELECT 1 FROM public.companies c
        WHERE c.id = bids.bidder_company_id AND c.status = 'verified'
    )
    AND EXISTS (
        SELECT 1 FROM public.tenders t
        WHERE t.id = bids.tender_id
          AND t.status = 'published'
          AND t.awarded_bid_id IS NULL
          AND t.submission_deadline > now()
    )
);

DO $verify$
DECLARE
    v_column record;
    v_role text;
    v_count integer;
    v_insert_columns text[] := ARRAY[
        'tender_id', 'bidder_company_id', 'submitted_by',
        'amount', 'proposal_summary', 'status'
    ];
    v_update_columns text[] := ARRAY['amount', 'proposal_summary'];
BEGIN
    FOR v_column IN
        SELECT attname::text AS column_name FROM pg_attribute
        WHERE attrelid = 'public.bids'::regclass
          AND attnum > 0 AND NOT attisdropped
    LOOP
        IF has_column_privilege(
            'authenticated', 'public.bids', v_column.column_name, 'INSERT'
        ) IS DISTINCT FROM (
            v_column.column_name = ANY(v_insert_columns)
        ) THEN
            RAISE EXCEPTION 'Unexpected INSERT privilege: %', v_column.column_name;
        END IF;
        IF has_column_privilege(
            'authenticated', 'public.bids', v_column.column_name, 'UPDATE'
        ) IS DISTINCT FROM (
            v_column.column_name = ANY(v_update_columns)
        ) THEN
            RAISE EXCEPTION 'Unexpected UPDATE privilege: %', v_column.column_name;
        END IF;
        IF has_column_privilege(
            'anon', 'public.bids', v_column.column_name, 'INSERT'
        ) OR has_column_privilege(
            'anon', 'public.bids', v_column.column_name, 'UPDATE'
        ) THEN
            RAISE EXCEPTION 'Unsafe anonymous privilege remains: %', v_column.column_name;
        END IF;
    END LOOP;

    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated']
    LOOP
        IF has_table_privilege(v_role, 'public.bids', 'DELETE')
           OR has_table_privilege(v_role, 'public.bids', 'TRUNCATE')
        THEN
            RAISE EXCEPTION 'Unsafe destructive privilege: %', v_role;
        END IF;
    END LOOP;

    IF NOT EXISTS (
        SELECT 1 FROM pg_class
        WHERE oid = 'public.bids'::regclass AND relrowsecurity
    ) THEN
        RAISE EXCEPTION 'Bid RLS is disabled';
    END IF;

    SELECT count(*) INTO v_count FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'bids'
      AND permissive = 'RESTRICTIVE'
      AND (
        (policyname = 'restrict_direct_bid_submission' AND cmd = 'INSERT')
        OR (policyname = 'restrict_direct_bid_editing' AND cmd = 'UPDATE')
      );
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'Required restrictive bid policies missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.bids'::regclass
          AND conname = 'bids_positive_finite_amount_check'
          AND contype = 'c' AND convalidated
    ) THEN
        RAISE EXCEPTION 'Required bid amount constraint missing';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.bids'::regclass
          AND conname = 'bids_tender_id_bidder_company_id_key'
          AND contype = 'u' AND convalidated
    ) THEN
        RAISE EXCEPTION 'Required duplicate bid constraint missing';
    END IF;

    SELECT count(*) INTO v_count FROM pg_trigger
    WHERE tgrelid = 'public.bids'::regclass
      AND tgname = 'prevent_bid_identity_changes_trigger'
      AND tgfoid = 'public.prevent_bid_identity_changes()'::regprocedure
      AND NOT tgisinternal AND tgenabled IN ('O', 'A');
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'Required bid identity trigger missing';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.bids
        WHERE amount IS NULL OR NOT (amount > 0 AND amount < 'Infinity'::numeric)
    ) THEN
        RAISE EXCEPTION 'Invalid existing bid amount detected';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.tenders t
        LEFT JOIN public.bids b ON b.id = t.awarded_bid_id
        WHERE t.awarded_bid_id IS NOT NULL
          AND (b.id IS NULL OR b.tender_id IS DISTINCT FROM t.id
               OR b.status IS DISTINCT FROM 'awarded')
    ) THEN
        RAISE EXCEPTION 'Invalid awarded bid relationship detected';
    END IF;
END;
$verify$;
COMMIT;
