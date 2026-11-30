-- Owner-tested administrative document review hardening.
BEGIN;

SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef(
        'public.admin_review_document(uuid,public.document_scan_status,text)'
        ::regprocedure
    )) NOT IN (
        '057c63e17ea63e1698f054249c911512',
        '988ee0ad051340da22ddeb923ef7e833'
    ) THEN
        RAISE EXCEPTION 'Unexpected administration function version';
    END IF;
END;
$preflight$;

CREATE OR REPLACE FUNCTION public.admin_review_document(
    p_document_id uuid,
    p_scan_status public.document_scan_status,
    p_note text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_actor_id uuid := auth.uid();
    v_actor_role public.app_role;
    v_document record;
    v_note text := nullif(trim(coalesce(p_note, '')), '');
BEGIN
    IF v_actor_id IS NULL THEN
        RAISE EXCEPTION 'Not authenticated';
    END IF;

    SELECT role
    INTO v_actor_role
    FROM public.profiles
    WHERE id = v_actor_id;

    IF v_actor_role IS DISTINCT FROM 'admin' THEN
        RAISE EXCEPTION
            'Only admins can review uploaded documents';
    END IF;

    IF p_scan_status IS NULL
       OR p_scan_status NOT IN (
           'clean', 'quarantined', 'rejected'
       )
    THEN
        RAISE EXCEPTION 'Invalid scan status';
    END IF;

    IF p_scan_status IN ('quarantined', 'rejected')
       AND v_note IS NULL
    THEN
        RAISE EXCEPTION
            'A reason is required when quarantining or rejecting a document';
    END IF;

    SELECT *
    INTO v_document
    FROM public.documents
    WHERE id = p_document_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Document not found';
    END IF;

    UPDATE public.documents
    SET
        scan_status = p_scan_status,
        scan_note = v_note,

        approved_by = CASE
            WHEN p_scan_status = 'clean'
            THEN v_actor_id
            ELSE NULL
        END,

        approved_at = CASE
            WHEN p_scan_status = 'clean'
            THEN now()
            ELSE NULL
        END,

        rejected_at = CASE
            WHEN p_scan_status = 'rejected'
            THEN now()
            ELSE NULL
        END,

        quarantined_at = CASE
            WHEN p_scan_status = 'quarantined'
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
        v_actor_id,
        'document_scan_status_updated',
        'documents',
        p_document_id,
        jsonb_build_object(
            'scan_status', v_document.scan_status,
            'file_name', v_document.file_name
        ),
        jsonb_build_object(
            'scan_status', p_scan_status,
            'scan_note', v_note,
            'file_name', v_document.file_name
        )
    );

    RETURN jsonb_build_object(
        'success', true,
        'document_id', p_document_id,
        'scan_status', p_scan_status
    );
END;
$function$;

REVOKE EXECUTE ON FUNCTION
    public.admin_review_document(
        uuid, public.document_scan_status, text
    )
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    public.admin_review_document(
        uuid, public.document_scan_status, text
    )
TO authenticated;

DO $verify$
DECLARE
    v_function regprocedure :=
        'public.admin_review_document(uuid,public.document_scan_status,text)'
        ::regprocedure;
BEGIN
    IF md5(pg_get_functiondef(v_function)) <>
        '988ee0ad051340da22ddeb923ef7e833'
    THEN
        RAISE EXCEPTION
            'Installed function does not match tested version';
    END IF;

    IF has_function_privilege(
        'anon', v_function, 'EXECUTE'
    ) OR NOT has_function_privilege(
        'authenticated', v_function, 'EXECUTE'
    ) THEN
        RAISE EXCEPTION 'Unexpected execution privileges';
    END IF;
END;
$verify$;

COMMIT;
