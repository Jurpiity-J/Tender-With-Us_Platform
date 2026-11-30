-- Record the owner-applied scanner RPC execution restriction.
BEGIN;

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef(
        'public.record_document_scan_result(uuid,public.document_scan_status,text,text,jsonb,text,text)'::regprocedure
    )) <> '355dee851f660aae6ff0d4f3f08cef26' THEN
        RAISE EXCEPTION 'Unexpected scanner function version';
    END IF;
END;
$preflight$;

REVOKE EXECUTE ON FUNCTION
    public.record_document_scan_result(
        uuid,public.document_scan_status,text,text,jsonb,text,text
    )
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
    public.record_document_scan_result(
        uuid,public.document_scan_status,text,text,jsonb,text,text
    )
TO service_role;

DO $verify$
DECLARE
    v_function regprocedure :=
        'public.record_document_scan_result(uuid,public.document_scan_status,text,text,jsonb,text,text)'::regprocedure;
BEGIN
    IF has_function_privilege('anon', v_function, 'EXECUTE')
       OR has_function_privilege('authenticated', v_function, 'EXECUTE')
       OR NOT has_function_privilege('service_role', v_function, 'EXECUTE')
       OR md5(pg_get_functiondef(v_function)) <>
          '355dee851f660aae6ff0d4f3f08cef26'
    THEN
        RAISE EXCEPTION 'Scanner execution authorization verification failed';
    END IF;
END;
$verify$;

COMMIT;
