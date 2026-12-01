-- Owner-tested scanner status-transition hardening.
BEGIN;

SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef(
        'public.record_document_scan_result(uuid,public.document_scan_status,text,text,jsonb,text,text)'
        ::regprocedure
    )) NOT IN (
        '355dee851f660aae6ff0d4f3f08cef26',
        '0a0ff0af12bad9f134bf2617c1c1434a'
    ) THEN
        RAISE EXCEPTION
            'Unexpected scanner function version';
    END IF;
END;
$preflight$;

CREATE OR REPLACE FUNCTION public.record_document_scan_result(
    p_document_id uuid,
    p_scan_status public.document_scan_status,
    p_scan_provider text,
    p_scan_external_id text,
    p_scan_result jsonb,
    p_scan_note text,
    p_last_scan_error text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_document record;
BEGIN
    IF p_scan_status IS NULL THEN
        RAISE EXCEPTION 'Invalid scan status';
    END IF;

    SELECT *
    INTO v_document
    FROM public.documents
    WHERE id = p_document_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Document not found';
    END IF;

    -- Never overwrite a finalized document.

    IF v_document.scan_status IS DISTINCT FROM
        'pending_scan'::public.document_scan_status
    THEN
        RETURN jsonb_build_object(
            'success', false,
            'skipped', true,
            'reason', 'Document is no longer pending scan',
            'document_id', p_document_id,
            'scan_status', v_document.scan_status
        );
    END IF;

    UPDATE public.documents
    SET
        scan_status = p_scan_status,
        scan_provider = p_scan_provider,
        scan_external_id = p_scan_external_id,
        scan_result = p_scan_result,
        scan_note = p_scan_note,
        last_scan_error = p_last_scan_error,

        scanned_at = CASE
            WHEN p_scan_status IN (
                'clean', 'quarantined', 'rejected'
            )
            THEN now()
            ELSE scanned_at
        END,

        approved_by = NULL,

        approved_at = CASE
            WHEN p_scan_status = 'clean'
            THEN now()
            ELSE NULL
        END,

        quarantined_at = CASE
            WHEN p_scan_status = 'quarantined'
            THEN now()
            ELSE NULL
        END,

        rejected_at = CASE
            WHEN p_scan_status = 'rejected'
            THEN now()
            ELSE NULL
        END

    WHERE id = p_document_id;

    INSERT INTO public.audit_log (
        actor_profile_id,
        action,
        table_name,
        record_id,
        old_data,
        new_data
    )
    VALUES (
        NULL,
        'document_auto_scan_result',
        'documents',
        p_document_id,
        jsonb_build_object(
            'scan_status', v_document.scan_status,
            'scan_provider', v_document.scan_provider,
            'scan_external_id', v_document.scan_external_id
        ),
        jsonb_build_object(
            'scan_status', p_scan_status,
            'scan_provider', p_scan_provider,
            'scan_external_id', p_scan_external_id,
            'scan_note', p_scan_note,
            'last_scan_error', p_last_scan_error
        )
    );

    RETURN jsonb_build_object(
        'success', true,
        'skipped', false,
        'document_id', p_document_id,
        'scan_status', p_scan_status
    );
END;
$function$;

REVOKE EXECUTE ON FUNCTION
    public.record_document_scan_result(
        uuid,
        public.document_scan_status,
        text,
        text,
        jsonb,
        text,
        text
    )
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
    public.record_document_scan_result(
        uuid,
        public.document_scan_status,
        text,
        text,
        jsonb,
        text,
        text
    )
TO service_role;

DO $verify$
DECLARE
    v_function regprocedure :=
        'public.record_document_scan_result(uuid,public.document_scan_status,text,text,jsonb,text,text)'
        ::regprocedure;
BEGIN
    IF md5(pg_get_functiondef(v_function)) <>
        '0a0ff0af12bad9f134bf2617c1c1434a'
    THEN
        RAISE EXCEPTION
            'Installed scanner does not match tested version';
    END IF;

    IF has_function_privilege(
        'anon', v_function, 'EXECUTE'
    ) OR has_function_privilege(
        'authenticated', v_function, 'EXECUTE'
    ) OR NOT has_function_privilege(
        'service_role', v_function, 'EXECUTE'
    ) THEN
        RAISE EXCEPTION
            'Unexpected scanner execution permissions';
    END IF;
END;
$verify$;

COMMIT;
