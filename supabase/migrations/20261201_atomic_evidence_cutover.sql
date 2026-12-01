-- Owner-tested evidence cutover. Generalized backfill: refuse ambiguous or
-- invalid legacy attachments rather than embedding demo fixture identifiers.
BEGIN;
SET LOCAL lock_timeout = '5s';
LOCK TABLE public.milestones, public.documents, public.audit_log IN SHARE ROW EXCLUSIVE MODE;

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef('public.submit_milestone_evidence_v2(uuid,text,text,text)'::regprocedure)) <> '9dc6a54c8308bcc30f0c0b66cf08431f'
       OR md5(pg_get_functiondef('public.enforce_milestone_evidence_verification()'::regprocedure)) <> '218e447544e3f3f926d3bba322c120ba'
       OR md5(pg_get_functiondef('public.submit_milestone_evidence(uuid,text,text)'::regprocedure)) <> '152b2a4ceec5587bad887478928bfc84'
       OR md5(pg_get_functiondef('public.review_milestone_evidence(uuid,text,text)'::regprocedure)) <> 'f9ac90e34e0f540d945f9a44d3f37858'
       OR md5(pg_get_functiondef('public.validate_milestone_amounts()'::regprocedure)) <> 'd595b589c308ac3c04593432dc4b8222'
    THEN RAISE EXCEPTION 'Unexpected evidence function version'; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.milestones'::regclass AND conname='milestones_current_evidence_fkey' AND convalidated)
    THEN RAISE EXCEPTION 'Required evidence relationship constraint missing'; END IF;
    IF EXISTS (SELECT 1 FROM public.milestones WHERE evidence_document_id IS NOT NULL)
       OR EXISTS (SELECT 1 FROM pg_trigger WHERE tgfoid='public.enforce_milestone_evidence_verification()'::regprocedure AND NOT tgisinternal)
    THEN RAISE EXCEPTION 'Evidence workflow already partially activated'; END IF;
    IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id='tender-documents' AND NOT public AND file_size_limit=10485760 AND cardinality(allowed_mime_types)=5 AND allowed_mime_types @> ARRAY['application/pdf','image/jpeg','image/png','image/webp','text/plain']::text[])
    THEN RAISE EXCEPTION 'Required bucket configuration missing'; END IF;
END;
$preflight$;

DO $backfill$
DECLARE
    v_candidate record;
    v_document uuid;
    v_rows integer;
BEGIN
    FOR v_candidate IN
        SELECT m.id, count(d.id) AS candidate_count
        FROM public.milestones m
        JOIN public.documents d ON d.milestone_id=m.id
        WHERE d.purpose='milestone_evidence'
          AND (m.submitted_at IS NULL OR d.created_at>=m.submitted_at)
        GROUP BY m.id
    LOOP
        IF v_candidate.candidate_count <> 1 THEN
            RAISE EXCEPTION 'Ambiguous current evidence for milestone %',v_candidate.id;
        END IF;
        SELECT d.id INTO STRICT v_document
        FROM public.documents d
        JOIN public.milestones m ON m.id=d.milestone_id AND m.tender_id=d.tender_id AND m.submitted_by=d.uploaded_by
        JOIN storage.objects o ON o.bucket_id=d.bucket_id AND o.name=d.storage_path
        JOIN public.tenders t ON t.id=m.tender_id
        JOIN public.bids b ON b.id=t.awarded_bid_id AND b.tender_id=t.id
        JOIN public.profiles p ON p.id=d.uploaded_by AND p.company_id=b.bidder_company_id
        JOIN public.companies c ON c.id=p.company_id
        WHERE m.id=v_candidate.id AND m.status='submitted' AND m.evidence_document_id IS NULL
          AND d.purpose='milestone_evidence' AND d.scan_status='clean' AND d.bucket_id='tender-documents'
          AND d.bid_id IS NULL AND d.company_id IS NULL AND d.created_at>=m.submitted_at
          AND split_part(d.storage_path,'/',1)='quarantine'
          AND split_part(d.storage_path,'/',2)=d.uploaded_by::text
          AND split_part(d.storage_path,'/',3)<>''
          AND cardinality(string_to_array(d.storage_path,'/'))=3
          AND strpos(d.storage_path,chr(92))=0
          AND d.file_size_bytes BETWEEN 1 AND 10485760
          AND d.mime_type IN ('application/pdf','image/jpeg','image/png','image/webp','text/plain')
          AND coalesce(to_jsonb(o)->>'owner_id',to_jsonb(o)->>'owner')=d.uploaded_by::text
          AND (CASE WHEN o.metadata->>'size' ~ '^[0-9]+$' THEN (o.metadata->>'size')::numeric END)=d.file_size_bytes
          AND o.metadata->>'mimetype'=d.mime_type
          AND t.status IN ('awarded','in_progress') AND b.status='awarded'
          AND p.role='bidder' AND c.status='verified'
          AND NOT EXISTS (SELECT 1 FROM public.transactions tr WHERE tr.milestone_id=m.id AND tr.status<>'reversed');
        UPDATE public.milestones SET evidence_document_id=v_document WHERE id=v_candidate.id AND evidence_document_id IS NULL;
        GET DIAGNOSTICS v_rows=ROW_COUNT;
        IF v_rows<>1 THEN RAISE EXCEPTION 'Evidence backfill failed'; END IF;
    END LOOP;
END;
$backfill$;

CREATE TRIGGER enforce_milestone_evidence_verification_trigger
BEFORE UPDATE OF status ON public.milestones
FOR EACH ROW WHEN (NEW.status='verified' AND OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION public.enforce_milestone_evidence_verification();

REVOKE EXECUTE ON FUNCTION public.submit_milestone_evidence_v2(uuid,text,text,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.submit_milestone_evidence_v2(uuid,text,text,text) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.submit_milestone_evidence(uuid,text,text) FROM PUBLIC, anon, authenticated, service_role;
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLE public.documents FROM PUBLIC, anon, authenticated;

DO $revoke$
DECLARE v_columns text;
BEGIN
    SELECT string_agg(quote_ident(attname), ', ' ORDER BY attnum) INTO v_columns FROM pg_attribute
    WHERE attrelid='public.documents'::regclass AND attnum>0 AND NOT attisdropped;
    EXECUTE format('REVOKE INSERT (%s), UPDATE (%s) ON TABLE public.documents FROM PUBLIC, anon, authenticated',v_columns,v_columns);
END;
$revoke$;

ALTER POLICY "Restrict direct application audit events" ON public.audit_log WITH CHECK (
    actor_profile_id=auth.uid() AND (
        (table_name='tenders' AND action IN ('tender_created','tender_published'))
        OR (table_name='bids' AND action IN ('bid_submitted','bid_updated'))
        OR (table_name='milestones' AND action='milestone_created')
    )
);

DO $verify$
DECLARE
    v_role text;
    v_v2 regprocedure := 'public.submit_milestone_evidence_v2(uuid,text,text,text)'::regprocedure;
    v_legacy regprocedure := 'public.submit_milestone_evidence(uuid,text,text)'::regprocedure;
    v_guard regprocedure := 'public.enforce_milestone_evidence_verification()'::regprocedure;
BEGIN
    IF NOT has_function_privilege('authenticated',v_v2,'EXECUTE') OR has_function_privilege('anon',v_v2,'EXECUTE') OR has_function_privilege('service_role',v_v2,'EXECUTE')
    THEN RAISE EXCEPTION 'Unexpected V2 execution permissions'; END IF;
    FOREACH v_role IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF has_function_privilege(v_role,v_legacy,'EXECUTE') OR has_function_privilege(v_role,v_guard,'EXECUTE')
        THEN RAISE EXCEPTION 'Unsafe legacy or guard execution: %',v_role; END IF;
    END LOOP;
    FOREACH v_role IN ARRAY ARRAY['anon','authenticated'] LOOP
        IF has_any_column_privilege(v_role,'public.documents','INSERT') OR has_any_column_privilege(v_role,'public.documents','UPDATE') OR has_table_privilege(v_role,'public.documents','DELETE') OR has_table_privilege(v_role,'public.documents','TRUNCATE')
        THEN RAISE EXCEPTION 'Unsafe direct document write: %',v_role; END IF;
    END LOOP;
    IF NOT has_function_privilege('authenticated','public.review_milestone_evidence(uuid,text,text)','EXECUTE')
       OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.milestones'::regclass AND tgfoid=v_guard AND tgname='enforce_milestone_evidence_verification_trigger' AND tgenabled IN ('O','A') AND NOT tgisinternal)
    THEN RAISE EXCEPTION 'Review path or verification trigger unavailable'; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='audit_log' AND policyname='Restrict direct application audit events' AND permissive='RESTRICTIVE' AND position('milestone_evidence_file_attached' IN with_check)=0)
    THEN RAISE EXCEPTION 'Obsolete attachment audit permission remains'; END IF;
    IF (SELECT count(*) FROM pg_class WHERE oid IN ('public.documents'::regclass,'public.milestones'::regclass) AND relrowsecurity)<>2
    THEN RAISE EXCEPTION 'Evidence table RLS disabled'; END IF;
    IF EXISTS (SELECT 1 FROM public.documents d JOIN public.milestones m ON m.id=d.milestone_id WHERE d.purpose='milestone_evidence' AND (m.submitted_at IS NULL OR d.created_at>=m.submitted_at) AND m.evidence_document_id IS DISTINCT FROM d.id)
    THEN RAISE EXCEPTION 'Unlinked current evidence remains'; END IF;
END;
$verify$;
NOTIFY pgrst, 'reload schema';
COMMIT;
