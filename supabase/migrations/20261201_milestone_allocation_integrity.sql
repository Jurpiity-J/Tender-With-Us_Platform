-- Owner-tested milestone allocation constraints and client write restrictions.
BEGIN;
SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef(
        'public.validate_milestone_amounts()'::regprocedure
    )) <> '3bfcc6105f95995c5b5781202579be98'
    THEN
        RAISE EXCEPTION 'Unexpected milestone validation function version';
    END IF;
END;
$preflight$;

REVOKE INSERT, UPDATE, DELETE
ON TABLE public.milestones
FROM PUBLIC, anon, authenticated;

DO $revoke$
DECLARE
    v_columns text;
BEGIN
    SELECT string_agg(quote_ident(attname), ', ' ORDER BY attnum)
    INTO v_columns
    FROM pg_attribute
    WHERE attrelid = 'public.milestones'::regclass
      AND attnum > 0 AND NOT attisdropped;
    EXECUTE format(
        'REVOKE INSERT (%s), UPDATE (%s)
         ON TABLE public.milestones
         FROM PUBLIC, anon, authenticated',
        v_columns, v_columns
    );
END;
$revoke$;

GRANT INSERT (
    tender_id, title, description, sequence_number,
    due_date, amount, status
)
ON public.milestones TO authenticated;

ALTER TABLE public.milestones
ADD CONSTRAINT milestones_positive_amount_check
CHECK (amount > 0 AND amount < 'Infinity'::numeric);

ALTER TABLE public.milestones
ADD CONSTRAINT milestones_positive_sequence_check
CHECK (sequence_number > 0);

DROP POLICY IF EXISTS restrict_direct_milestone_creation
ON public.milestones;

CREATE POLICY restrict_direct_milestone_creation
ON public.milestones AS RESTRICTIVE FOR INSERT TO authenticated
WITH CHECK (
    auth.uid() IS NOT NULL
    AND public.current_user_role() = 'sponsor'
    AND status = 'pending'
    AND amount > 0
    AND sequence_number > 0
    AND submitted_by IS NULL
    AND submitted_at IS NULL
    AND verified_by IS NULL
    AND verified_at IS NULL
    AND progress_summary IS NULL
    AND evidence_url IS NULL
    AND verification_note IS NULL
    AND rejected_at IS NULL
    AND EXISTS (
        SELECT 1
        FROM public.tenders t
        JOIN public.companies c
            ON c.id = t.sponsor_company_id
        JOIN public.bids b
            ON b.id = t.awarded_bid_id
           AND b.tender_id = t.id
        WHERE t.id = milestones.tender_id
          AND t.sponsor_company_id = public.current_user_company_id()
          AND t.status IN ('awarded', 'in_progress')
          AND c.status = 'verified'
    )
);

CREATE OR REPLACE FUNCTION
    public.validate_milestone_amounts()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
    v_awarded_bid_id uuid;
    v_awarded_amount numeric;
    v_existing_total numeric;
BEGIN
    SELECT awarded_bid_id
    INTO v_awarded_bid_id
    FROM public.tenders
    WHERE id = NEW.tender_id;

    IF v_awarded_bid_id IS NULL THEN
        RAISE EXCEPTION
            'Milestones can only be created after a tender has been awarded';
    END IF;

    SELECT amount
    INTO v_awarded_amount
    FROM public.bids
    WHERE id = v_awarded_bid_id
      AND tender_id = NEW.tender_id;

    IF v_awarded_amount IS NULL THEN
        RAISE EXCEPTION
            'Valid awarded bid amount could not be found';
    END IF;

    SELECT coalesce(sum(amount), 0)
    INTO v_existing_total
    FROM public.milestones
    WHERE tender_id = NEW.tender_id
      AND id IS DISTINCT FROM NEW.id;

    IF v_existing_total + NEW.amount > v_awarded_amount THEN
        RAISE EXCEPTION
            'Total milestone amount cannot exceed awarded bid amount';
    END IF;

    RETURN NEW;
END;
$function$;

DO $verify$
DECLARE
    v_column record;
    v_count integer;
    v_role text;
    v_allowed text[] := ARRAY[
        'tender_id', 'title', 'description', 'sequence_number',
        'due_date', 'amount', 'status'
    ];
BEGIN
    IF md5(pg_get_functiondef(
        'public.validate_milestone_amounts()'::regprocedure
    )) <> 'd595b589c308ac3c04593432dc4b8222'
    THEN
        RAISE EXCEPTION 'Installed trigger does not match tested version';
    END IF;
    FOR v_column IN
        SELECT attname::text AS column_name
        FROM pg_attribute
        WHERE attrelid = 'public.milestones'::regclass
          AND attnum > 0 AND NOT attisdropped
    LOOP
        IF has_column_privilege(
            'authenticated', 'public.milestones', v_column.column_name, 'INSERT'
        ) IS DISTINCT FROM (
            v_column.column_name = ANY(v_allowed)
        ) THEN
            RAISE EXCEPTION 'Unexpected INSERT privilege: %', v_column.column_name;
        END IF;
        IF has_column_privilege(
            'authenticated', 'public.milestones', v_column.column_name, 'UPDATE'
        ) OR has_column_privilege(
            'anon', 'public.milestones', v_column.column_name, 'INSERT'
        ) OR has_column_privilege(
            'anon', 'public.milestones', v_column.column_name, 'UPDATE'
        ) THEN
            RAISE EXCEPTION 'Unsafe milestone write privilege: %', v_column.column_name;
        END IF;
    END LOOP;
    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated']
    LOOP
        IF has_table_privilege(v_role, 'public.milestones', 'DELETE')
           OR has_table_privilege(v_role, 'public.milestones', 'TRUNCATE')
        THEN
            RAISE EXCEPTION 'Unsafe destructive privilege: %', v_role;
        END IF;
    END LOOP;
    IF NOT EXISTS (
        SELECT 1 FROM pg_class
        WHERE oid = 'public.milestones'::regclass AND relrowsecurity
    ) THEN
        RAISE EXCEPTION 'Milestone RLS is disabled';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'public' AND tablename = 'milestones'
          AND policyname = 'restrict_direct_milestone_creation'
          AND permissive = 'RESTRICTIVE' AND cmd = 'INSERT'
    ) THEN
        RAISE EXCEPTION 'Restrictive milestone creation policy missing';
    END IF;
    SELECT count(*) INTO v_count
    FROM pg_constraint
    WHERE conrelid = 'public.milestones'::regclass
      AND contype = 'c' AND convalidated
      AND conname IN (
          'milestones_positive_amount_check',
          'milestones_positive_sequence_check'
      );
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'Required milestone constraints missing';
    END IF;
    SELECT count(*) INTO v_count
    FROM pg_trigger
    WHERE tgrelid = 'public.milestones'::regclass
      AND tgfoid = 'public.validate_milestone_amounts()'::regprocedure
      AND NOT tgisinternal AND tgenabled IN ('O', 'A');
    IF v_count <> 1 THEN
        RAISE EXCEPTION 'Unexpected enabled allocation trigger count';
    END IF;
END;
$verify$;
COMMIT;
