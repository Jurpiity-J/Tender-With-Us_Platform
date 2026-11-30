-- Demo database: record the already-installed completion authorization fix.
-- Original and installed checksums were reported by the project owner.
-- This is a delta migration, not a complete database bootstrap.
-- Execute as the authorized migration owner in a transaction.
BEGIN;

DO $patch$
DECLARE
    v_definition text;
    v_checksum text;
    v_original text := E'\nbegin\n  select *\n  into v_tender';
    v_replacement text := $guard$

begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  if p_actor_id is distinct from auth.uid() then
    raise exception 'Invalid audit actor';
  end if;

  if not exists (
    select 1
    from public.profiles p
    join public.companies c
      on c.id = p.company_id
    join public.tenders t
      on t.sponsor_company_id = p.company_id
    where p.id = auth.uid()
      and p.role = 'sponsor'
      and c.status = 'verified'
      and t.id = p_tender_id
  ) then
    raise exception
      'Only verified sponsors can complete their own tenders';
  end if;

  select *
  into v_tender$guard$;
BEGIN
    v_definition := pg_get_functiondef(
        'public.complete_tender_if_ready(uuid,uuid)'::regprocedure
    );
    v_checksum := md5(v_definition);

    IF v_checksum = '59e5112b6420aaed0c9871c504358ffd' THEN
        RAISE NOTICE 'Completion authorization guard already installed';
    ELSIF v_checksum = '13bce718a3e4ee77c7618fd1107cfaaf' THEN
        v_definition := replace(v_definition, E'\r\n', E'\n');
        IF length(v_definition) -
           length(replace(v_definition, v_original, ''))
           <> length(v_original) THEN
            RAISE EXCEPTION 'Authorization insertion point changed';
        END IF;
        EXECUTE replace(v_definition, v_original, v_replacement);
    ELSE
        RAISE EXCEPTION 'Unexpected completion function checksum: %', v_checksum;
    END IF;
END;
$patch$;

REVOKE EXECUTE ON FUNCTION public.complete_tender_if_ready(uuid,uuid)
FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_tender_if_ready(uuid,uuid)
TO authenticated;

DO $verify$
DECLARE
    v_definition text := pg_get_functiondef(
        'public.complete_tender_if_ready(uuid,uuid)'::regprocedure
    );
BEGIN
    IF md5(v_definition) <> '59e5112b6420aaed0c9871c504358ffd'
       OR has_function_privilege('anon',
           'public.complete_tender_if_ready(uuid,uuid)', 'EXECUTE')
       OR NOT has_function_privilege('authenticated',
           'public.complete_tender_if_ready(uuid,uuid)', 'EXECUTE')
       OR v_definition NOT LIKE '%p_actor_id is distinct from auth.uid()%'
       OR v_definition NOT LIKE '%t.sponsor_company_id = p.company_id%'
       OR v_definition NOT LIKE '%c.status = ''verified''%' THEN
        RAISE EXCEPTION 'Completion authorization verification failed';
    END IF;
END;
$verify$;

COMMIT;
