-- Owner-tested direct tender lifecycle restrictions.
BEGIN;
SET LOCAL lock_timeout = '5s';

REVOKE INSERT, UPDATE, DELETE
ON TABLE public.tenders
FROM PUBLIC, anon, authenticated;

DO $revoke$
DECLARE
    v_columns text;
BEGIN
    SELECT string_agg(quote_ident(attname), ', ' ORDER BY attnum)
    INTO v_columns
    FROM pg_attribute
    WHERE attrelid = 'public.tenders'::regclass
      AND attnum > 0
      AND NOT attisdropped;

    EXECUTE format(
        'REVOKE INSERT (%s), UPDATE (%s)
         ON TABLE public.tenders
         FROM PUBLIC, anon, authenticated',
        v_columns, v_columns
    );
END;
$revoke$;

GRANT INSERT (
    sponsor_company_id, created_by, title, description,
    category, region, currency, estimated_value,
    submission_deadline, planned_start_date, planned_end_date, status
)
ON public.tenders TO authenticated;

GRANT UPDATE (status, published_at)
ON public.tenders TO authenticated;

DROP POLICY IF EXISTS restrict_direct_tender_creation
ON public.tenders;
CREATE POLICY restrict_direct_tender_creation
ON public.tenders AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK (
    auth.uid() IS NOT NULL
    AND public.current_user_role() = 'sponsor'
    AND created_by = auth.uid()
    AND sponsor_company_id = public.current_user_company_id()
    AND status = 'draft'
    AND awarded_bid_id IS NULL
    AND published_at IS NULL
    AND estimated_value > 0
    AND EXISTS (
        SELECT 1 FROM public.companies c
        WHERE c.id = tenders.sponsor_company_id
          AND c.status = 'verified'
    )
);

DROP POLICY IF EXISTS restrict_direct_tender_publication
ON public.tenders;
CREATE POLICY restrict_direct_tender_publication
ON public.tenders AS RESTRICTIVE FOR UPDATE TO authenticated
USING (
    auth.uid() IS NOT NULL
    AND public.current_user_role() = 'sponsor'
    AND created_by = auth.uid()
    AND sponsor_company_id = public.current_user_company_id()
    AND status = 'draft'
    AND awarded_bid_id IS NULL
    AND EXISTS (
        SELECT 1 FROM public.companies c
        WHERE c.id = tenders.sponsor_company_id
          AND c.status = 'verified'
    )
)
WITH CHECK (
    auth.uid() IS NOT NULL
    AND public.current_user_role() = 'sponsor'
    AND created_by = auth.uid()
    AND sponsor_company_id = public.current_user_company_id()
    AND status = 'published'
    AND awarded_bid_id IS NULL
    AND published_at IS NOT NULL
    AND submission_deadline > now()
    AND EXISTS (
        SELECT 1 FROM public.companies c
        WHERE c.id = tenders.sponsor_company_id
          AND c.status = 'verified'
    )
);

DO $verify$
DECLARE
    v_column record;
    v_insert_columns text[] := ARRAY[
        'sponsor_company_id', 'created_by', 'title', 'description',
        'category', 'region', 'currency', 'estimated_value',
        'submission_deadline', 'planned_start_date', 'planned_end_date', 'status'
    ];
    v_update_columns text[] := ARRAY['status', 'published_at'];
    v_policy_count integer;
BEGIN
    FOR v_column IN
        SELECT attname::text AS column_name
        FROM pg_attribute
        WHERE attrelid = 'public.tenders'::regclass
          AND attnum > 0 AND NOT attisdropped
    LOOP
        IF has_column_privilege(
            'authenticated', 'public.tenders', v_column.column_name, 'INSERT'
        ) IS DISTINCT FROM (
            v_column.column_name = ANY(v_insert_columns)
        ) THEN
            RAISE EXCEPTION 'Unexpected INSERT privilege: %', v_column.column_name;
        END IF;
        IF has_column_privilege(
            'authenticated', 'public.tenders', v_column.column_name, 'UPDATE'
        ) IS DISTINCT FROM (
            v_column.column_name = ANY(v_update_columns)
        ) THEN
            RAISE EXCEPTION 'Unexpected UPDATE privilege: %', v_column.column_name;
        END IF;
        IF has_column_privilege(
            'anon', 'public.tenders', v_column.column_name, 'INSERT'
        ) OR has_column_privilege(
            'anon', 'public.tenders', v_column.column_name, 'UPDATE'
        ) THEN
            RAISE EXCEPTION 'Unsafe anonymous write permission remains';
        END IF;
    END LOOP;
    IF has_table_privilege('authenticated', 'public.tenders', 'DELETE')
       OR has_table_privilege('anon', 'public.tenders', 'DELETE') THEN
        RAISE EXCEPTION 'Unsafe tender DELETE permission remains';
    END IF;
    IF has_table_privilege('authenticated', 'public.tenders', 'TRUNCATE')
       OR has_table_privilege('anon', 'public.tenders', 'TRUNCATE') THEN
        RAISE EXCEPTION 'Unsafe tender TRUNCATE permission remains';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_class
        WHERE oid = 'public.tenders'::regclass AND relrowsecurity
    ) THEN
        RAISE EXCEPTION 'Tender RLS is disabled';
    END IF;
    SELECT count(*) INTO v_policy_count
    FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'tenders'
      AND permissive = 'RESTRICTIVE'
      AND (
        (policyname = 'restrict_direct_tender_creation' AND cmd = 'INSERT')
        OR (policyname = 'restrict_direct_tender_publication' AND cmd = 'UPDATE')
      );
    IF v_policy_count <> 2 THEN
        RAISE EXCEPTION 'Required restrictive policies missing';
    END IF;
END;
$verify$;
COMMIT;
