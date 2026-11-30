-- Owner-tested schema qualification for milestone validation trigger.
BEGIN;

SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef(
        'public.validate_milestone_amounts()'
        ::regprocedure
    )) NOT IN (
        'd58ce601bb886eee167bfbf5206406d7',
        '3bfcc6105f95995c5b5781202579be98'
    ) THEN
        RAISE EXCEPTION
            'Unexpected milestone validation function version';
    END IF;
END;
$preflight$;

CREATE OR REPLACE FUNCTION
    public.validate_milestone_amounts()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
    v_awarded_bid_id uuid;
    v_awarded_amount numeric(14,2);
    v_existing_total numeric(14,2);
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
    WHERE id = v_awarded_bid_id;

    IF v_awarded_amount IS NULL THEN
        RAISE EXCEPTION
            'Awarded bid amount could not be found';
    END IF;

    SELECT coalesce(sum(amount), 0)
    INTO v_existing_total
    FROM public.milestones
    WHERE tender_id = NEW.tender_id
      AND id <> NEW.id;

    IF v_existing_total + NEW.amount > v_awarded_amount THEN
        RAISE EXCEPTION
            'Total milestone amount cannot exceed awarded bid amount';
    END IF;

    RETURN NEW;
END;
$function$;

DO $verify$
DECLARE
    v_function regprocedure :=
        'public.validate_milestone_amounts()'
        ::regprocedure;
BEGIN
    IF md5(pg_get_functiondef(v_function)) <>
        '3bfcc6105f95995c5b5781202579be98'
    THEN
        RAISE EXCEPTION
            'Installed trigger does not match tested version';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_proc
        WHERE oid = v_function
          AND prosecdef
    ) THEN
        RAISE EXCEPTION
            'Trigger must remain SECURITY INVOKER';
    END IF;
END;
$verify$;

COMMIT;
