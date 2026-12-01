-- Owner-tested document metadata authorization.
-- Direct authenticated uploads intentionally limited to milestone evidence.
BEGIN;
SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
    IF EXISTS (
        SELECT 1 FROM public.documents
        GROUP BY bucket_id, storage_path HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Duplicate storage references exist';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_class
        WHERE oid = 'public.documents'::regclass AND relrowsecurity
    ) THEN
        RAISE EXCEPTION 'Document RLS is disabled';
    END IF;
END;
$preflight$;

REVOKE INSERT, UPDATE ON TABLE public.documents
FROM PUBLIC, anon, authenticated;

DO $permissions$
DECLARE
    v_columns text;
BEGIN
    SELECT string_agg(quote_ident(attname), ', ' ORDER BY attnum)
    INTO v_columns
    FROM pg_attribute
    WHERE attrelid = 'public.documents'::regclass
      AND attnum > 0 AND NOT attisdropped;
    EXECUTE format(
        'REVOKE INSERT (%s), UPDATE (%s) ON public.documents
         FROM PUBLIC, anon, authenticated',
        v_columns, v_columns
    );
END;
$permissions$;

GRANT INSERT (
    uploaded_by, tender_id, bid_id, milestone_id, company_id,
    file_name, storage_path, bucket_id, mime_type, file_size_bytes,
    purpose, scan_status, scan_note
) ON public.documents TO authenticated;

CREATE UNIQUE INDEX IF NOT EXISTS documents_unique_storage_reference
ON public.documents (bucket_id, storage_path);

DROP POLICY IF EXISTS "Restrict milestone evidence metadata"
ON public.documents;

CREATE POLICY "Restrict milestone evidence metadata"
ON public.documents
AS RESTRICTIVE
FOR INSERT TO authenticated
WITH CHECK (
    uploaded_by = auth.uid()
    AND bucket_id = 'tender-documents'
    AND split_part(storage_path, '/', 1) = 'quarantine'
    AND split_part(storage_path, '/', 2) = auth.uid()::text
    AND split_part(storage_path, '/', 3) <> ''
    AND array_length(string_to_array(storage_path, '/'), 1) = 3
    AND scan_status = 'pending_scan'
    AND (
        scan_note IS NULL
        OR scan_note = 'Uploaded to quarantine. Awaiting scan/review.'
    )
    AND purpose = 'milestone_evidence'
    AND bid_id IS NULL
    AND company_id IS NULL
    AND EXISTS (
        SELECT 1
        FROM public.milestones m
        JOIN public.tenders t ON t.id = m.tender_id
        JOIN public.bids b
          ON b.id = t.awarded_bid_id AND b.tender_id = t.id
        WHERE m.id = documents.milestone_id
          AND t.id = documents.tender_id
          AND b.bidder_company_id = public.current_user_company_id()
          AND public.current_user_role() = 'bidder'
    )
);

DO $verify$
DECLARE
    v_column record;
    v_allowed_columns text[] := ARRAY[
        'uploaded_by','tender_id','bid_id','milestone_id','company_id',
        'file_name','storage_path','bucket_id','mime_type','file_size_bytes',
        'purpose','scan_status','scan_note'
    ];
BEGIN
    IF has_any_column_privilege('authenticated','public.documents','UPDATE')
       OR has_any_column_privilege('anon','public.documents','UPDATE')
       OR has_any_column_privilege('anon','public.documents','INSERT')
    THEN
        RAISE EXCEPTION 'Unauthorized document write permissions remain';
    END IF;

    FOR v_column IN
        SELECT attname FROM pg_attribute
        WHERE attrelid = 'public.documents'::regclass
          AND attnum > 0 AND NOT attisdropped
    LOOP
        IF has_column_privilege(
            'authenticated','public.documents',v_column.attname::text,'INSERT'
        ) IS DISTINCT FROM (v_column.attname::text = ANY(v_allowed_columns))
        THEN
            RAISE EXCEPTION 'Unexpected INSERT permission for %', v_column.attname;
        END IF;

        IF NOT has_column_privilege(
            'service_role','public.documents',v_column.attname::text,'UPDATE'
        ) THEN
            RAISE EXCEPTION 'Scanner update permission missing for %', v_column.attname;
        END IF;
    END LOOP;

    IF NOT EXISTS (
        SELECT 1 FROM pg_index i
        JOIN pg_class c ON c.oid = i.indexrelid
        WHERE i.indrelid = 'public.documents'::regclass
          AND c.relname = 'documents_unique_storage_reference'
          AND i.indisunique AND i.indisvalid AND i.indisready
          AND pg_get_indexdef(i.indexrelid) =
              'CREATE UNIQUE INDEX documents_unique_storage_reference ON public.documents USING btree (bucket_id, storage_path)'
    ) THEN
        RAISE EXCEPTION 'Unique storage reference index verification failed';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'public' AND tablename = 'documents'
          AND policyname = 'Restrict milestone evidence metadata'
          AND permissive = 'RESTRICTIVE' AND cmd = 'INSERT'
          AND roles = ARRAY['authenticated']::name[]
    ) THEN
        RAISE EXCEPTION 'Restrictive metadata policy missing';
    END IF;
END;
$verify$;

COMMIT;
