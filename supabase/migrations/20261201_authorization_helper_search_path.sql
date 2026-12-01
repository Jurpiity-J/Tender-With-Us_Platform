-- Owner-tested authorization helper search-path hardening.
BEGIN;
SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef('public.current_user_company_id()'::regprocedure)) <> 'b9f9357b9e3f851cdaf221ac9a8e8924'
       OR md5(pg_get_functiondef('public.current_user_role()'::regprocedure)) <> 'df0c5c8d64a096f1e03f17cd4e57521f'
    THEN RAISE EXCEPTION 'Unexpected authorization helper version'; END IF;
END;
$preflight$;

CREATE TEMP TABLE step113_acl ON COMMIT DROP AS
SELECT p.oid AS function_oid, r.role_name,
       has_function_privilege(r.role_name,p.oid,'EXECUTE') AS execution_allowed,
       p.provolatile AS volatility, p.prosecdef AS security_definer,
       p.proowner AS function_owner, p.proacl AS function_acl
FROM pg_proc p CROSS JOIN (VALUES ('anon'),('authenticated'),('service_role')) AS r(role_name)
WHERE p.oid IN ('public.current_user_company_id()'::regprocedure,'public.current_user_role()'::regprocedure);

CREATE TEMP TABLE step113_baseline ON COMMIT DROP AS
SELECT (SELECT count(*) FROM public.profiles) AS profiles,
       (SELECT count(*) FROM public.companies) AS companies,
       (SELECT count(*) FROM public.tenders) AS tenders,
       (SELECT count(*) FROM public.bids) AS bids,
       (SELECT count(*) FROM public.milestones) AS milestones,
       (SELECT count(*) FROM public.documents) AS documents,
       (SELECT count(*) FROM public.transactions) AS transactions,
       (SELECT count(*) FROM public.audit_log) AS audit_events,
       (SELECT count(*) FROM public.news_feed) AS news_events,
       (SELECT md5(coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.id)::text,'[]')) FROM public.profiles p) AS profile_checksum,
       (SELECT md5(coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text,'[]')) FROM public.transactions t) AS transaction_checksum;

DO $patch$
DECLARE v_function regprocedure; v_definition text;
BEGIN
    FOREACH v_function IN ARRAY ARRAY['public.current_user_company_id()'::regprocedure,'public.current_user_role()'::regprocedure]
    LOOP
        v_definition := replace(pg_get_functiondef(v_function), E'\r\n', E'\n');
        IF length(v_definition)-length(replace(v_definition,'from profiles','')) <> length('from profiles')
        THEN RAISE EXCEPTION 'Unexpected helper structure: %',v_function; END IF;
        v_definition := replace(v_definition,'from profiles','from public.profiles');
        EXECUTE v_definition;
        EXECUTE format('ALTER FUNCTION %s SET search_path = %L',v_function,'');
    END LOOP;
END;
$patch$;

DO $verify$
BEGIN
    IF md5(pg_get_functiondef('public.current_user_company_id()'::regprocedure)) <> '3b4d3296d36ab5df81ed5fb7e936a25f'
       OR md5(pg_get_functiondef('public.current_user_role()'::regprocedure)) <> '3640c306c8ceb356f765574dc750f025'
    THEN RAISE EXCEPTION 'Installed helper differs from tested version'; END IF;
    IF (SELECT count(*) FROM pg_proc WHERE oid IN ('public.current_user_company_id()'::regprocedure,'public.current_user_role()'::regprocedure)
        AND prosecdef AND proconfig @> ARRAY['search_path=""'] AND pg_get_userbyid(proowner)='postgres') <> 2
    THEN RAISE EXCEPTION 'Authorization helper configuration invalid'; END IF;
    IF EXISTS (SELECT 1 FROM step113_acl a JOIN pg_proc p ON p.oid=a.function_oid
        WHERE has_function_privilege(a.role_name,a.function_oid,'EXECUTE') IS DISTINCT FROM a.execution_allowed
           OR p.provolatile IS DISTINCT FROM a.volatility OR p.prosecdef IS DISTINCT FROM a.security_definer
           OR p.proowner IS DISTINCT FROM a.function_owner OR p.proacl IS DISTINCT FROM a.function_acl)
    THEN RAISE EXCEPTION 'Unexpected helper permission or property change'; END IF;
END;
$verify$;

DO $identity_check$
DECLARE v_identity record; v_actual_role text; v_actual_company uuid; v_actual_identity uuid; v_tested integer := 0;
BEGIN
    FOR v_identity IN
        SELECT id AS actor_id, role::text AS expected_role, company_id AS expected_company, 'authenticated'::text AS database_role FROM public.profiles
        UNION ALL SELECT NULL::uuid,NULL::text,NULL::uuid,'anon'::text
    LOOP
        PERFORM set_config('request.jwt.claim.sub',coalesce(v_identity.actor_id::text,''),true);
        PERFORM set_config('request.jwt.claims',CASE WHEN v_identity.actor_id IS NULL THEN jsonb_build_object('role','anon')::text
            ELSE jsonb_build_object('sub',v_identity.actor_id,'role','authenticated')::text END,true);
        EXECUTE format('SET LOCAL ROLE %I',v_identity.database_role);
        SELECT public.current_user_role()::text,public.current_user_company_id(),auth.uid() INTO v_actual_role,v_actual_company,v_actual_identity;
        RESET ROLE;
        IF v_actual_role IS DISTINCT FROM v_identity.expected_role OR v_actual_company IS DISTINCT FROM v_identity.expected_company
           OR v_actual_identity IS DISTINCT FROM v_identity.actor_id
        THEN RAISE EXCEPTION 'Authorization helper identity mismatch'; END IF;
        v_tested := v_tested+1;
    END LOOP;
    PERFORM set_config('request.jwt.claim.sub','',true);
    PERFORM set_config('request.jwt.claims','{}',true);
    RAISE NOTICE 'All % authorization identities verified',v_tested;
END;
$identity_check$;

DO $preservation$
DECLARE v_baseline record;
BEGIN
    SELECT * INTO STRICT v_baseline FROM step113_baseline;
    IF (SELECT count(*) FROM public.profiles)<>v_baseline.profiles
       OR (SELECT count(*) FROM public.companies)<>v_baseline.companies
       OR (SELECT count(*) FROM public.tenders)<>v_baseline.tenders
       OR (SELECT count(*) FROM public.bids)<>v_baseline.bids
       OR (SELECT count(*) FROM public.milestones)<>v_baseline.milestones
       OR (SELECT count(*) FROM public.documents)<>v_baseline.documents
       OR (SELECT count(*) FROM public.transactions)<>v_baseline.transactions
       OR (SELECT count(*) FROM public.audit_log)<>v_baseline.audit_events
       OR (SELECT count(*) FROM public.news_feed)<>v_baseline.news_events
       OR (SELECT md5(coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.id)::text,'[]')) FROM public.profiles p) IS DISTINCT FROM v_baseline.profile_checksum
       OR (SELECT md5(coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.id)::text,'[]')) FROM public.transactions t) IS DISTINCT FROM v_baseline.transaction_checksum
    THEN RAISE EXCEPTION 'Original data changed'; END IF;
END;
$preservation$;
NOTIFY pgrst, 'reload schema';
COMMIT;
