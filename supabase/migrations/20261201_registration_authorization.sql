-- Record the owner-tested registration authorization patch.
-- Delta migration: requires the existing demo schema and known function version.
BEGIN;

DO $check$
DECLARE
    v_checksum text := md5(pg_get_functiondef(
        'public.complete_user_registration(text,text,text,text,text)'::regprocedure
    ));
BEGIN
    IF v_checksum NOT IN (
        'a1abac6e8d06b1a23bc5fac85cab31de',
        '8277b8f4293dc56ab38e8dacd293497b'
    ) THEN
        RAISE EXCEPTION 'Unexpected registration function version: %', v_checksum;
    END IF;
END;
$check$;

CREATE OR REPLACE FUNCTION public.complete_user_registration(
    p_full_name text,
    p_role text,
    p_company_name text DEFAULT NULL,
    p_registration_number text DEFAULT NULL,
    p_tax_number text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    v_user_id uuid := auth.uid();
    v_company_id uuid;
    v_role public.app_role;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'not_authenticated';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM public.profiles
        WHERE id = v_user_id
    ) THEN
        RAISE EXCEPTION 'profile_already_exists';
    END IF;

    IF p_role IS NULL
       OR p_role NOT IN (
           'sponsor', 'bidder', 'public_user'
       )
    THEN
        RAISE EXCEPTION 'invalid_role';
    END IF;

    IF p_full_name IS NULL
       OR length(trim(p_full_name)) = 0
    THEN
        RAISE EXCEPTION 'full_name_required';
    END IF;

    v_role := p_role::public.app_role;

    IF v_role IN ('sponsor', 'bidder') THEN

        IF p_company_name IS NULL
           OR length(trim(p_company_name)) = 0
        THEN
            RAISE EXCEPTION 'company_name_required';
        END IF;

        INSERT INTO public.companies (
            name,
            registration_number,
            tax_number,
            status
        )
        VALUES (
            trim(p_company_name),
            nullif(trim(p_registration_number), ''),
            nullif(trim(p_tax_number), ''),
            'pending'
        )
        RETURNING id INTO v_company_id;

    END IF;

    INSERT INTO public.profiles (
        id,
        company_id,
        full_name,
        role
    )
    VALUES (
        v_user_id,
        v_company_id,
        trim(p_full_name),
        v_role
    );

END;
$function$;

REVOKE EXECUTE ON FUNCTION
    public.complete_user_registration(text,text,text,text,text)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION
    public.complete_user_registration(text,text,text,text,text)
TO authenticated;

REVOKE INSERT, UPDATE
ON TABLE public.profiles
FROM PUBLIC, anon, authenticated;

REVOKE
    INSERT (id, company_id, full_name, role, created_at),
    UPDATE (id, company_id, full_name, role, created_at)
ON TABLE public.profiles
FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS "Users can create their own profile"
ON public.profiles;

DO $verify$
DECLARE
    v_checksum text;
BEGIN
    v_checksum := md5(pg_get_functiondef(
        'public.complete_user_registration(text,text,text,text,text)'::regprocedure
    ));

    IF v_checksum <> '8277b8f4293dc56ab38e8dacd293497b' THEN
        RAISE EXCEPTION 'Unexpected secured checksum: %', v_checksum;
    END IF;

    IF has_function_privilege('anon',
        'public.complete_user_registration(text,text,text,text,text)', 'EXECUTE')
       OR NOT has_function_privilege('authenticated',
        'public.complete_user_registration(text,text,text,text,text)', 'EXECUTE')
    THEN
        RAISE EXCEPTION 'Registration execution permissions incorrect';
    END IF;

    IF has_any_column_privilege('authenticated', 'public.profiles', 'INSERT')
       OR has_any_column_privilege('authenticated', 'public.profiles', 'UPDATE')
       OR has_any_column_privilege('anon', 'public.profiles', 'INSERT')
       OR has_any_column_privilege('anon', 'public.profiles', 'UPDATE')
    THEN
        RAISE EXCEPTION 'Direct profile writes still enabled';
    END IF;

    IF EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'public'
          AND tablename = 'profiles'
          AND policyname = 'Users can create their own profile'
    ) THEN
        RAISE EXCEPTION 'Old profile creation policy still exists';
    END IF;
END;
$verify$;

COMMIT;
