-- Owner-tested review authorization and pending payment creation guards.
BEGIN;

SET LOCAL lock_timeout = '5s';

DO $preflight$
BEGIN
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

DO $patch$
DECLARE
    v_definition text;
    v_patch record;
    v_matches integer;
BEGIN
    v_definition := pg_get_functiondef(
        'public.review_milestone_evidence(uuid,text,text)'
        ::regprocedure
    );

    IF md5(v_definition) = 'f9ac90e34e0f540d945f9a44d3f37858' THEN
        RETURN;
    END IF;

    IF md5(v_definition) <>
        '87c4d62647ace75067d4dd5ce7684ebf'
    THEN
        RAISE EXCEPTION
            'Unexpected evidence review function version';
    END IF;

    v_definition := replace(
        v_definition, E'\r\n', E'\n'
    );

    FOR v_patch IN
        SELECT *
        FROM (VALUES
            (
                'v_actor_role app_role;',
                'v_actor_role public.app_role;',
                1
            ),
            (
                'v_actor_company_status company_status;',
                'v_actor_company_status public.company_status;',
                1
            ),
            ('from profiles', 'from public.profiles', 1),
            ('left join companies', 'left join public.companies', 1),
            ('from milestones', 'from public.milestones', 1),
            ('from tenders', 'from public.tenders', 1),
            ('from bids', 'from public.bids', 1),
            ('from transactions', 'from public.transactions', 1),
            ('update milestones', 'update public.milestones', 2),
            ('insert into transactions', 'insert into public.transactions', 1),
            ('insert into audit_log', 'insert into public.audit_log', 2),
            ('insert into news_feed', 'insert into public.news_feed', 2),
            (
                'if p_decision not in',
                'if p_decision is null or p_decision not in',
                1
            ),
            (
                'v_tender.sponsor_company_id <> v_actor_company_id',
                'v_tender.sponsor_company_id is distinct from v_actor_company_id',
                1
            ),
            (
                'if v_tender.awarded_bid_id is null then',
                $guard$
  if v_tender.status not in ('awarded', 'in_progress') then
    raise exception 'Only active tenders can have milestone evidence reviewed';
  end if;

  if v_tender.awarded_bid_id is null then$guard$,
                1
            ),
            (
                'if p_decision = ''verified'' then',
                $guard$
  if v_awarded_bid.tender_id is distinct from v_tender.id then
    raise exception 'Awarded bid does not belong to this tender';
  end if;

  if p_decision = 'rejected' and exists (
    select 1
    from public.transactions
    where milestone_id = p_milestone_id
      and status <> 'reversed'
  ) then
    raise exception 'A payment transaction already exists for this milestone';
  end if;

  if p_decision = 'verified' then
    if v_milestone.amount is null or v_milestone.amount <= 0 then
      raise exception 'Milestone amount must be positive';
    end if;

    if not exists (
      select 1
      from public.companies
      where id = v_awarded_bid.bidder_company_id
        and status = 'verified'
    ) then
      raise exception 'Payment recipient company must be verified';
    end if;
$guard$,
                1
            )
        ) AS patches(
            original_text,
            replacement_text,
            expected_matches
        )
    LOOP
        v_matches := (
            length(v_definition) -
            length(replace(
                v_definition,
                v_patch.original_text,
                ''
            ))
        ) / length(v_patch.original_text);

        IF v_matches <> v_patch.expected_matches THEN
            RAISE EXCEPTION
                'Unexpected patch match count for: %',
                v_patch.original_text;
        END IF;

        v_definition := replace(
            v_definition,
            v_patch.original_text,
            v_patch.replacement_text
        );
    END LOOP;

    EXECUTE v_definition;
END;
$patch$;

ALTER FUNCTION
    public.review_milestone_evidence(uuid,text,text)
SET search_path = '';

REVOKE EXECUTE ON FUNCTION
    public.review_milestone_evidence(uuid,text,text)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    public.review_milestone_evidence(uuid,text,text)
TO authenticated;

DO $verify$
DECLARE
    v_function regprocedure :=
        'public.review_milestone_evidence(uuid,text,text)'
        ::regprocedure;
BEGIN
    IF md5(pg_get_functiondef(v_function)) <>
        'f9ac90e34e0f540d945f9a44d3f37858'
    THEN
        RAISE EXCEPTION
            'Installed review function does not match tested version';
    END IF;

    IF has_function_privilege(
        'anon', v_function, 'EXECUTE'
    ) OR NOT has_function_privilege(
        'authenticated', v_function, 'EXECUTE'
    ) THEN
        RAISE EXCEPTION
            'Unexpected review function execution permissions';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_proc
        WHERE oid = v_function
          AND prosecdef
    ) THEN
        RAISE EXCEPTION
            'Required SECURITY DEFINER configuration missing';
    END IF;
END;
$verify$;

COMMIT;
