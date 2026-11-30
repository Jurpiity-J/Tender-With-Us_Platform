-- Owner-verified removal of client TRUNCATE privileges.
BEGIN;

SET LOCAL lock_timeout = '5s';

REVOKE TRUNCATE ON TABLE
    public.audit_log,
    public.bids,
    public.companies,
    public.documents,
    public.flags,
    public.milestones,
    public.news_feed,
    public.profiles,
    public.tenders,
    public.transactions
FROM PUBLIC, anon, authenticated;

DO $verify$
DECLARE
    v_table record;
    v_role text;
    v_verified integer := 0;
BEGIN
    FOR v_table IN
        SELECT c.oid, c.relname, c.relrowsecurity
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public'
          AND c.relkind IN ('r', 'p')
    LOOP
        FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated']
        LOOP
            IF has_table_privilege(v_role, v_table.oid, 'TRUNCATE') THEN
                RAISE EXCEPTION
                    'Unsafe TRUNCATE privilege remains: % on %',
                    v_role, v_table.relname;
            END IF;
        END LOOP;

        IF NOT v_table.relrowsecurity THEN
            RAISE EXCEPTION 'RLS disabled on table: %', v_table.relname;
        END IF;

        v_verified := v_verified + 1;
    END LOOP;

    RAISE NOTICE
        'Verified % public tables against client TRUNCATE access',
        v_verified;
END;
$verify$;

COMMIT;
