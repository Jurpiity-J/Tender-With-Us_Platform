-- Exact owner-tested staged evidence functions. Preserve CRLF inside stored bodies.
BEGIN;
SET LOCAL lock_timeout = '5s';
DO $preflight$
BEGIN
    IF md5(pg_get_functiondef('public.submit_milestone_evidence(uuid,text,text)'::regprocedure)) <> '152b2a4ceec5587bad887478928bfc84'
       OR md5(pg_get_functiondef('public.review_milestone_evidence(uuid,text,text)'::regprocedure)) <> 'f9ac90e34e0f540d945f9a44d3f37858'
       OR md5(pg_get_functiondef('public.validate_milestone_amounts()'::regprocedure)) <> 'd595b589c308ac3c04593432dc4b8222'
    THEN RAISE EXCEPTION 'Unexpected evidence dependencies'; END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='public.milestones'::regclass AND conname='milestones_current_evidence_fkey' AND convalidated)
    THEN RAISE EXCEPTION 'Evidence relationship constraint missing'; END IF;
    IF NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id='tender-documents' AND NOT public AND file_size_limit=10485760 AND cardinality(allowed_mime_types)=5 AND allowed_mime_types @> ARRAY['application/pdf','image/jpeg','image/png','image/webp','text/plain']::text[])
    THEN RAISE EXCEPTION 'Required bucket restrictions missing'; END IF;
    IF to_regprocedure('public.submit_milestone_evidence_v2(uuid,text,text,text)') IS NOT NULL OR to_regprocedure('public.enforce_milestone_evidence_verification()') IS NOT NULL
    THEN RAISE EXCEPTION 'Staged functions already exist'; END IF;
END;
$preflight$;
-- Preserve stored CRLF body for enforce_milestone_evidence_verification.
DO $install$
DECLARE
    v_body text := $body$
DECLARE
    v_document record;
    v_object record;
BEGIN

    -- Only enforce the gate when entering verified status.

    IF NEW.status IS DISTINCT FROM 'verified'
       OR OLD.status IS NOT DISTINCT FROM NEW.status
    THEN
        RETURN NEW;
    END IF;


    -- =====================================================
    -- TEXT-ONLY AND HISTORICAL EVIDENCE
    -- =====================================================

    IF NEW.evidence_document_id IS NULL THEN

        -- A current attachment must not be silently ignored.
        -- Historical attachments do not qualify as current.

        IF EXISTS (
            SELECT 1
            FROM public.documents d
            WHERE d.milestone_id = NEW.id
              AND d.purpose = 'milestone_evidence'
              AND (
                  NEW.submitted_at IS NULL
                  OR d.created_at >= NEW.submitted_at
              )
        ) THEN
            RAISE EXCEPTION
                'Current evidence attachment is not linked';
        END IF;

        RETURN NEW;

    END IF;


    -- =====================================================
    -- VALIDATE CURRENT DOCUMENT IDENTITY
    -- =====================================================

    -- Lock the document against concurrent scan-status
    -- changes while verification is being performed.

    SELECT *
    INTO v_document
    FROM public.documents
    WHERE id = NEW.evidence_document_id
    FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Current evidence document not found';
    END IF;

    IF v_document.milestone_id
        IS DISTINCT FROM NEW.id

       OR v_document.tender_id
        IS DISTINCT FROM NEW.tender_id

       OR v_document.uploaded_by
        IS DISTINCT FROM NEW.submitted_by

       OR v_document.purpose
        IS DISTINCT FROM 'milestone_evidence'

       OR v_document.bucket_id
        IS DISTINCT FROM 'tender-documents'

       OR v_document.bid_id IS NOT NULL

       OR v_document.company_id IS NOT NULL
    THEN
        RAISE EXCEPTION
            'Current evidence document relationship is invalid';
    END IF;


    -- =====================================================
    -- VALIDATE SECURITY SCAN STATUS
    -- =====================================================

    IF v_document.scan_status
        IS DISTINCT FROM 'clean'
    THEN
        RAISE EXCEPTION
            'Current evidence document must be clean before verification';
    END IF;


    -- =====================================================
    -- VALIDATE STORAGE PATH
    -- =====================================================

    IF split_part(v_document.storage_path, '/', 1)
        IS DISTINCT FROM 'quarantine'

       OR split_part(v_document.storage_path, '/', 2)
        IS DISTINCT FROM NEW.submitted_by::text

       OR split_part(v_document.storage_path, '/', 3) = ''

       OR cardinality(
           string_to_array(v_document.storage_path, '/')
       ) IS DISTINCT FROM 3

       OR strpos(v_document.storage_path, chr(92)) > 0
    THEN
        RAISE EXCEPTION
            'Current evidence storage path is invalid';
    END IF;


    -- =====================================================
    -- VERIFY ACTUAL STORAGE OBJECT
    -- =====================================================

    SELECT
        o.id,

        coalesce(
            to_jsonb(o)->>'owner_id',
            to_jsonb(o)->>'owner'
        ) AS owner_identifier,

        o.metadata

    INTO v_object

    FROM storage.objects o
    WHERE o.bucket_id = v_document.bucket_id
      AND o.name = v_document.storage_path;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Current evidence storage object is missing';
    END IF;

    IF v_object.owner_identifier
        IS DISTINCT FROM NEW.submitted_by::text
    THEN
        RAISE EXCEPTION
            'Current evidence storage owner does not match';
    END IF;


    -- =====================================================
    -- VERIFY FILE SIZE
    -- =====================================================

    IF (
        v_object.metadata->>'size' ~ '^[0-9]+$'
    ) IS NOT TRUE THEN
        RAISE EXCEPTION
            'Current evidence file size metadata is invalid';
    END IF;

    IF v_document.file_size_bytes IS NULL

       OR v_document.file_size_bytes
          NOT BETWEEN 1 AND 10485760

       OR (v_object.metadata->>'size')::numeric
          IS DISTINCT FROM v_document.file_size_bytes::numeric
    THEN
        RAISE EXCEPTION
            'Current evidence file size does not match';
    END IF;


    -- =====================================================
    -- VERIFY MIME TYPE
    -- =====================================================

    IF v_document.mime_type IS NULL

       OR v_document.mime_type NOT IN (
           'application/pdf',
           'image/jpeg',
           'image/png',
           'image/webp',
           'text/plain'
       )

       OR v_object.metadata->>'mimetype'
          IS DISTINCT FROM v_document.mime_type
    THEN
        RAISE EXCEPTION
            'Current evidence MIME type does not match';
    END IF;

    RETURN NEW;

END;
$body$;
BEGIN
    EXECUTE $header$CREATE OR REPLACE FUNCTION public.enforce_milestone_evidence_verification()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$$header$
        || replace(replace(v_body, chr(13)||chr(10), chr(10)), chr(10), chr(13)||chr(10))
        || '$function$';
END;
$install$;
-- submit_milestone_evidence_v2: captured function definition, owner-verified checksum 9dc6a54c8308bcc30f0c0b66cf08431f.
-- Reconstruct original CRLF body even if checkout uses LF.
DO $install$
DECLARE
    v_body text := $body$
DECLARE
    v_actor_id uuid := auth.uid();

    v_actor_role public.app_role;
    v_actor_company_id uuid;
    v_actor_company_status public.company_status;

    v_milestone record;
    v_tender record;
    v_awarded_bid record;

    v_storage_object record;
    v_document_id uuid;
    v_file_name text;
    v_file_size bigint;
    v_mime_type text;

    v_summary text :=
        trim(coalesce(p_progress_summary, ''));

    v_evidence_url text :=
        nullif(trim(coalesce(p_evidence_url, '')), '');

    v_storage_path text :=
        nullif(trim(coalesce(p_storage_path, '')), '');

BEGIN

    -- Authenticate the requesting user.

    IF v_actor_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    SELECT
        p.role,
        p.company_id,
        c.status
    INTO
        v_actor_role,
        v_actor_company_id,
        v_actor_company_status
    FROM public.profiles p
    LEFT JOIN public.companies c
        ON c.id = p.company_id
    WHERE p.id = v_actor_id;

    IF v_actor_role IS DISTINCT FROM 'bidder' THEN
        RAISE EXCEPTION
            'Only bidders can submit milestone evidence';
    END IF;

    IF v_actor_company_id IS NULL THEN
        RAISE EXCEPTION
            'Bidder account is not linked to a company';
    END IF;

    IF v_actor_company_status IS DISTINCT FROM 'verified' THEN
        RAISE EXCEPTION
            'Bidder company must be verified';
    END IF;


    -- Validate the submission content.

    IF length(v_summary) < 10 THEN
        RAISE EXCEPTION
            'Progress summary is required';
    END IF;

    IF v_evidence_url IS NOT NULL
       AND (
           v_evidence_url !~*
               '^https://[a-z0-9]([a-z0-9.-]*[a-z0-9])?(:[0-9]{1,5})?([/?#][^[:space:][:cntrl:]]*)?$'
           OR strpos(v_evidence_url, chr(92)) > 0
       )
    THEN
        RAISE EXCEPTION
            'Evidence URL must be a valid HTTPS link';
    END IF;


    -- Lock the milestone against simultaneous submissions.

    SELECT *
    INTO v_milestone
    FROM public.milestones
    WHERE id = p_milestone_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Milestone not found';
    END IF;

    IF v_milestone.status NOT IN (
        'pending',
        'rejected'
    ) THEN
        RAISE EXCEPTION
            'Only pending or rejected milestones can be submitted';
    END IF;


    -- Validate tender lifecycle.

    SELECT *
    INTO v_tender
    FROM public.tenders
    WHERE id = v_milestone.tender_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Tender not found';
    END IF;

    IF v_tender.status NOT IN (
        'awarded',
        'in_progress'
    ) THEN
        RAISE EXCEPTION
            'Milestone evidence can only be submitted for awarded or active tenders';
    END IF;

    IF v_tender.awarded_bid_id IS NULL THEN
        RAISE EXCEPTION
            'Tender has no awarded bid';
    END IF;


    -- Verify winning bidder relationship.

    SELECT *
    INTO v_awarded_bid
    FROM public.bids
    WHERE id = v_tender.awarded_bid_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Awarded bid not found';
    END IF;

    IF v_awarded_bid.tender_id
        IS DISTINCT FROM v_tender.id
    THEN
        RAISE EXCEPTION
            'Awarded bid does not belong to this tender';
    END IF;

    IF v_awarded_bid.status IS DISTINCT FROM 'awarded' THEN
        RAISE EXCEPTION
            'Winning bid is not in awarded status';
    END IF;

    IF v_awarded_bid.bidder_company_id
        IS DISTINCT FROM v_actor_company_id
    THEN
        RAISE EXCEPTION
            'Only the winning bidder can submit evidence for this milestone';
    END IF;


    -- Prevent submission where an active payment exists.

    IF EXISTS (
        SELECT 1
        FROM public.transactions
        WHERE milestone_id = p_milestone_id
          AND status <> 'reversed'
    ) THEN
        RAISE EXCEPTION
            'An active payment already exists for this milestone';
    END IF;


    -- =====================================================
    -- OPTIONAL FILE ATTACHMENT VALIDATION
    -- =====================================================

    IF v_storage_path IS NOT NULL THEN

        -- Enforce caller-owned quarantine paths.

        IF split_part(v_storage_path, '/', 1)
            IS DISTINCT FROM 'quarantine'
           OR split_part(v_storage_path, '/', 2)
            IS DISTINCT FROM v_actor_id::text
           OR split_part(v_storage_path, '/', 3) = ''
           OR cardinality(
               string_to_array(v_storage_path, '/')
           ) IS DISTINCT FROM 3
           OR strpos(v_storage_path, chr(92)) > 0
        THEN
            RAISE EXCEPTION
                'Invalid evidence storage path';
        END IF;


        -- Retrieve the actual staged storage object.

        SELECT
            o.id,

            coalesce(
                to_jsonb(o)->>'owner_id',
                to_jsonb(o)->>'owner'
            ) AS owner_identifier,

            o.metadata

        INTO v_storage_object

        FROM storage.objects o
        WHERE o.bucket_id = 'tender-documents'
          AND o.name = v_storage_path;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'Evidence storage object not found';
        END IF;

        IF v_storage_object.owner_identifier
            IS DISTINCT FROM v_actor_id::text
        THEN
            RAISE EXCEPTION
                'Evidence storage object ownership mismatch';
        END IF;


        -- Prevent reusing previously registered objects.

        IF EXISTS (
            SELECT 1
            FROM public.documents d
            WHERE d.bucket_id = 'tender-documents'
              AND d.storage_path = v_storage_path
        ) THEN
            RAISE EXCEPTION
                'Evidence storage object already registered';
        END IF;


        -- Derive file metadata from the storage object
        -- rather than trusting client-supplied values.

        IF (
            v_storage_object.metadata->>'size'
            ~ '^[0-9]+$'
        ) IS NOT TRUE THEN
            RAISE EXCEPTION
                'Invalid evidence file size metadata';
        END IF;

        IF (v_storage_object.metadata->>'size')::numeric
            NOT BETWEEN 1 AND 10485760
        THEN
            RAISE EXCEPTION
                'Evidence file size exceeds allowed limits';
        END IF;

        v_file_size :=
            (v_storage_object.metadata->>'size')::bigint;

        v_mime_type :=
            v_storage_object.metadata->>'mimetype';

        IF v_mime_type IS NULL
           OR v_mime_type NOT IN (
               'application/pdf',
               'image/jpeg',
               'image/png',
               'image/webp',
               'text/plain'
           )
        THEN
            RAISE EXCEPTION
                'Evidence MIME type is not allowed';
        END IF;


        -- Derive filename from the stored object path.
        -- Remove the generated UUID prefix when present.

        v_file_name := regexp_replace(
            split_part(v_storage_path, '/', 3),
            '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}-',
            ''
        );

        IF length(v_file_name) = 0 THEN
            RAISE EXCEPTION
                'Invalid evidence filename';
        END IF;

        IF NOT (
            (
                v_mime_type = 'application/pdf'
                AND lower(v_file_name) LIKE '%.pdf'
            )
            OR (
                v_mime_type = 'image/jpeg'
                AND (
                    lower(v_file_name) LIKE '%.jpg'
                    OR lower(v_file_name) LIKE '%.jpeg'
                )
            )
            OR (
                v_mime_type = 'image/png'
                AND lower(v_file_name) LIKE '%.png'
            )
            OR (
                v_mime_type = 'image/webp'
                AND lower(v_file_name) LIKE '%.webp'
            )
            OR (
                v_mime_type = 'text/plain'
                AND lower(v_file_name) LIKE '%.txt'
            )
        ) THEN
            RAISE EXCEPTION
                'Evidence filename does not match MIME type';
        END IF;


        -- Register document metadata.
        -- Scan status is always controlled by the database.

        INSERT INTO public.documents (
            uploaded_by,
            tender_id,
            milestone_id,
            file_name,
            storage_path,
            bucket_id,
            mime_type,
            file_size_bytes,
            purpose,
            scan_status,
            scan_note
        )
        VALUES (
            v_actor_id,
            v_tender.id,
            p_milestone_id,
            v_file_name,
            v_storage_path,
            'tender-documents',
            v_mime_type,
            v_file_size,
            'milestone_evidence',
            'pending_scan',
            'Uploaded to quarantine. Awaiting scan/review.'
        )
        RETURNING id INTO v_document_id;

    END IF;


    -- =====================================================
    -- ATOMIC MILESTONE SUBMISSION
    -- =====================================================

    UPDATE public.milestones
    SET
        status = 'submitted',
        progress_summary = v_summary,
        evidence_url = v_evidence_url,
        submitted_by = v_actor_id,
        submitted_at = now(),

        evidence_document_id = v_document_id,

        verified_by = NULL,
        verified_at = NULL,
        verification_note = NULL,
        rejected_at = NULL

    WHERE id = p_milestone_id;


    -- Preserve the tender lifecycle transition.

    IF v_tender.status = 'awarded' THEN
        UPDATE public.tenders
        SET status = 'in_progress'
        WHERE id = v_tender.id
          AND status = 'awarded';
    END IF;


    -- Record authoritative submission audit event.

    INSERT INTO public.audit_log (
        actor_profile_id,
        action,
        table_name,
        record_id,
        old_data,
        new_data
    )
    VALUES (
        v_actor_id,
        'milestone_evidence_submitted',
        'milestones',
        p_milestone_id,

        jsonb_build_object(
            'status', v_milestone.status,
            'progress_summary', v_milestone.progress_summary,
            'evidence_url', v_milestone.evidence_url,
            'evidence_document_id',
                v_milestone.evidence_document_id
        ),

        jsonb_build_object(
            'status', 'submitted',
            'progress_summary', v_summary,
            'evidence_url', v_evidence_url,
            'evidence_document_id', v_document_id,
            'has_file', v_document_id IS NOT NULL,
            'tender_id', v_tender.id,
            'tender_title', v_tender.title,
            'milestone_title', v_milestone.title
        )
    );


    -- Record public submission notification.

    INSERT INTO public.news_feed (
        tender_id,
        title,
        body,
        event_type
    )
    VALUES (
        v_tender.id,
        'Milestone evidence submitted',
        'Evidence has been submitted for milestone "' ||
        v_milestone.title ||
        '" on tender "' ||
        v_tender.title || '".',
        'milestone_submitted'
    );


    RETURN jsonb_build_object(
        'success', true,
        'tender_id', v_tender.id,
        'milestone_id', p_milestone_id,
        'status', 'submitted',
        'evidence_document_id', v_document_id,
        'attachment_pending_scan',
            v_document_id IS NOT NULL
    );

END;
$body$;
BEGIN
    EXECUTE $header$CREATE OR REPLACE FUNCTION public.submit_milestone_evidence_v2(p_milestone_id uuid, p_progress_summary text, p_evidence_url text, p_storage_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$$header$
        || replace(replace(v_body, chr(13)||chr(10), chr(10)), chr(10), chr(13)||chr(10))
        || '$function$';
END;
$install$;
REVOKE EXECUTE ON FUNCTION public.submit_milestone_evidence_v2(uuid,text,text,text), public.enforce_milestone_evidence_verification() FROM PUBLIC, anon, authenticated, service_role;
DO $verify$
DECLARE
    v_submission regprocedure := 'public.submit_milestone_evidence_v2(uuid,text,text,text)'::regprocedure;
    v_guard regprocedure := 'public.enforce_milestone_evidence_verification()'::regprocedure;
    v_role text;
BEGIN
    IF md5(pg_get_functiondef(v_submission)) <> '9dc6a54c8308bcc30f0c0b66cf08431f'
       OR md5(pg_get_functiondef(v_guard)) <> '218e447544e3f3f926d3bba322c120ba'
    THEN RAISE EXCEPTION 'Staged function checksum mismatch'; END IF;
    IF (SELECT count(*) FROM pg_proc WHERE oid IN (v_submission,v_guard) AND prosecdef AND proconfig @> ARRAY['search_path=""']) <> 2
    THEN RAISE EXCEPTION 'Unexpected staged security configuration'; END IF;
    FOREACH v_role IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
        IF has_function_privilege(v_role,v_submission,'EXECUTE') OR has_function_privilege(v_role,v_guard,'EXECUTE')
        THEN RAISE EXCEPTION 'Premature staged access: %',v_role; END IF;
    END LOOP;
    IF EXISTS (SELECT 1 FROM pg_trigger WHERE tgfoid=v_guard AND NOT tgisinternal)
       OR EXISTS (SELECT 1 FROM public.milestones WHERE evidence_document_id IS NOT NULL)
    THEN RAISE EXCEPTION 'Premature activation'; END IF;
    IF NOT has_function_privilege('authenticated','public.submit_milestone_evidence(uuid,text,text)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.review_milestone_evidence(uuid,text,text)','EXECUTE')
    THEN RAISE EXCEPTION 'Legacy paths unavailable'; END IF;
END;
$verify$;
COMMIT;
