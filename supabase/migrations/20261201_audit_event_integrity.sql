-- Record owner-tested interim audit permissions and reserved-event protection.
BEGIN;

SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_class
        WHERE oid = 'public.audit_log'::regclass
          AND relrowsecurity
    ) THEN
        RAISE EXCEPTION 'Audit-log RLS is disabled';
    END IF;
END;
$preflight$;

REVOKE UPDATE, DELETE, TRUNCATE
ON TABLE public.audit_log
FROM PUBLIC, anon, authenticated;

REVOKE INSERT
ON TABLE public.audit_log
FROM PUBLIC, anon;

DO $permissions$
DECLARE
    v_columns text;
BEGIN
    SELECT string_agg(
        quote_ident(attname), ', ' ORDER BY attnum
    )
    INTO v_columns
    FROM pg_attribute
    WHERE attrelid = 'public.audit_log'::regclass
      AND attnum > 0
      AND NOT attisdropped;

    EXECUTE format(
        'REVOKE UPDATE (%s)
         ON public.audit_log
         FROM PUBLIC, anon, authenticated',
        v_columns
    );

    EXECUTE format(
        'REVOKE INSERT (%s)
         ON public.audit_log
         FROM PUBLIC, anon',
        v_columns
    );
END;
$permissions$;

-- Recreate the tested policy for repeat installation.
DROP POLICY IF EXISTS "Restrict direct application audit events"
ON public.audit_log;

CREATE POLICY "Restrict direct application audit events"
ON public.audit_log
AS RESTRICTIVE
FOR INSERT
TO authenticated
WITH CHECK (
    actor_profile_id = auth.uid()
    AND (
        (
            table_name = 'tenders'
            AND action IN (
                'tender_created',
                'tender_published'
            )
        )
        OR
        (
            table_name = 'bids'
            AND action IN (
                'bid_submitted',
                'bid_updated'
            )
        )
        OR
        (
            table_name = 'milestones'
            AND action = 'milestone_created'
        )
        OR
        (
            table_name = 'documents'
            AND action = 'milestone_evidence_file_attached'
        )
    )
);

DO $verify$
DECLARE
    v_role text;
BEGIN
    FOREACH v_role IN ARRAY
        ARRAY['anon', 'authenticated']
    LOOP
        IF has_table_privilege(
            v_role, 'public.audit_log', 'TRUNCATE'
        ) OR has_table_privilege(
            v_role, 'public.audit_log', 'DELETE'
        ) OR has_any_column_privilege(
            v_role, 'public.audit_log', 'UPDATE'
        ) THEN
            RAISE EXCEPTION
                'Destructive audit permissions remain for %',
                v_role;
        END IF;
    END LOOP;

    IF has_any_column_privilege(
        'anon', 'public.audit_log', 'INSERT'
    ) THEN
        RAISE EXCEPTION
            'Anonymous audit INSERT remains enabled';
    END IF;

    IF NOT has_table_privilege(
        'authenticated', 'public.audit_log', 'INSERT'
    ) THEN
        RAISE EXCEPTION
            'Application audit INSERT unavailable';
    END IF;

    IF NOT has_table_privilege(
        'service_role', 'public.audit_log', 'INSERT'
    ) THEN
        RAISE EXCEPTION
            'Trusted service audit INSERT unavailable';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_policies
        WHERE schemaname = 'public'
          AND tablename = 'audit_log'
          AND policyname =
              'Restrict direct application audit events'
          AND permissive = 'RESTRICTIVE'
          AND cmd = 'INSERT'
          AND roles = ARRAY['authenticated']::name[]
    ) THEN
        RAISE EXCEPTION
            'Restrictive audit policy missing';
    END IF;
END;
$verify$;

COMMIT;
