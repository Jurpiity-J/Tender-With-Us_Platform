-- Owner-tested evidence submission authorization.
BEGIN;

SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
    IF md5(pg_get_functiondef(
        'public.submit_milestone_evidence(uuid,text,text)'
        ::regprocedure
    )) NOT IN (
        '161a642a99513575f7fd1025e18f049b',
        '152b2a4ceec5587bad887478928bfc84'
    )
    THEN
        RAISE EXCEPTION
            'Unexpected evidence submission function version';
    END IF;

    IF md5(pg_get_functiondef(
        'public.validate_milestone_amounts()'
        ::regprocedure
    )) <> '3bfcc6105f95995c5b5781202579be98'
    THEN
        RAISE EXCEPTION
            'Required milestone trigger correction missing';
    END IF;
END;
$preflight$;

CREATE OR REPLACE FUNCTION public.submit_milestone_evidence(
    p_milestone_id uuid,
    p_progress_summary text,
    p_evidence_url text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
    v_actor_id uuid := auth.uid();
    v_actor_role public.app_role;
    v_actor_company_id uuid;
    v_actor_company_status public.company_status;
    v_milestone record;
    v_tender record;
    v_awarded_bid record;
    v_summary text :=
        trim(coalesce(p_progress_summary, ''));
    v_evidence_url text :=
        nullif(trim(coalesce(p_evidence_url, '')), '');
BEGIN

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

    SELECT *
    INTO v_milestone
    FROM public.milestones
    WHERE id = p_milestone_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Milestone not found';
    END IF;

    IF v_milestone.status NOT IN ('pending', 'rejected') THEN
        RAISE EXCEPTION
            'Only pending or rejected milestones can be submitted';
    END IF;

    SELECT *
    INTO v_tender
    FROM public.tenders
    WHERE id = v_milestone.tender_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Tender not found';
    END IF;

    IF v_tender.status NOT IN ('awarded', 'in_progress') THEN
        RAISE EXCEPTION
            'Milestone evidence can only be submitted for awarded or active tenders';
    END IF;

    IF v_tender.awarded_bid_id IS NULL THEN
        RAISE EXCEPTION 'Tender has no awarded bid';
    END IF;

    SELECT *
    INTO v_awarded_bid
    FROM public.bids
    WHERE id = v_tender.awarded_bid_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Awarded bid not found';
    END IF;

    IF v_awarded_bid.tender_id IS DISTINCT FROM v_tender.id THEN
        RAISE EXCEPTION
            'Awarded bid does not belong to this tender';
    END IF;

    IF v_awarded_bid.bidder_company_id
        IS DISTINCT FROM v_actor_company_id
    THEN
        RAISE EXCEPTION
            'Only the winning bidder can submit evidence for this milestone';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.transactions
        WHERE milestone_id = p_milestone_id
          AND status <> 'reversed'
    ) THEN
        RAISE EXCEPTION
            'An active payment already exists for this milestone';
    END IF;

    IF length(v_summary) < 10 THEN
        RAISE EXCEPTION 'Progress summary is required';
    END IF;

    -- Optional evidence URLs must use HTTPS.
    -- Reject credentials, whitespace and backslashes.

    IF v_evidence_url IS NOT NULL
       AND (
           v_evidence_url !~*
               '^https://[a-z0-9]([a-z0-9.-]*[a-z0-9])?(:[0-9]{1,5})?([/?#][^[:space:][:cntrl:]]*)?$'
           OR strpos(v_evidence_url, chr(92)) > 0
       )
    THEN
        RAISE EXCEPTION 'Evidence URL must be a valid HTTPS link';
    END IF;

    UPDATE public.milestones
    SET
        status = 'submitted',
        progress_summary = v_summary,
        evidence_url = v_evidence_url,
        submitted_by = v_actor_id,
        submitted_at = now()
    WHERE id = p_milestone_id;

    IF v_tender.status = 'awarded' THEN
        UPDATE public.tenders
        SET status = 'in_progress'
        WHERE id = v_tender.id;
    END IF;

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
            'evidence_url', v_milestone.evidence_url
        ),
        jsonb_build_object(
            'status', 'submitted',
            'progress_summary', v_summary,
            'evidence_url', v_evidence_url,
            'tender_id', v_tender.id,
            'tender_title', v_tender.title,
            'milestone_title', v_milestone.title
        )
    );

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
        v_milestone.title || '" on tender "' ||
        v_tender.title || '".',
        'milestone_submitted'
    );

    RETURN jsonb_build_object(
        'success', true,
        'tender_id', v_tender.id,
        'milestone_id', p_milestone_id,
        'status', 'submitted'
    );

END;
$function$;

REVOKE EXECUTE ON FUNCTION
    public.submit_milestone_evidence(uuid,text,text)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    public.submit_milestone_evidence(uuid,text,text)
TO authenticated;

DO $verify$
DECLARE
    v_function regprocedure :=
        'public.submit_milestone_evidence(uuid,text,text)'
        ::regprocedure;
BEGIN
    IF md5(pg_get_functiondef(v_function)) <>
        '152b2a4ceec5587bad887478928bfc84'
    THEN
        RAISE EXCEPTION
            'Installed function does not match tested version';
    END IF;

    IF has_function_privilege(
        'anon', v_function, 'EXECUTE'
    ) OR NOT has_function_privilege(
        'authenticated', v_function, 'EXECUTE'
    ) THEN
        RAISE EXCEPTION
            'Unexpected submission execution permissions';
    END IF;
END;
$verify$;

COMMIT;
