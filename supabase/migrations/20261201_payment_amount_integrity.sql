-- Record the owner-tested demo payment amount guard and partial unique index.
-- Delta migration; requires the existing schema and known function version.
BEGIN;

DO $preflight$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.transactions t
        LEFT JOIN public.milestones m ON m.id = t.milestone_id
        WHERE t.status <> 'reversed'
          AND (m.id IS NULL OR t.amount IS NULL OR m.amount IS NULL
               OR t.amount <= 0 OR m.amount <= 0
               OR t.amount IS DISTINCT FROM m.amount)
    ) THEN
        RAISE EXCEPTION 'Existing payment amount inconsistencies found';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.transactions
        WHERE status <> 'reversed'
        GROUP BY milestone_id HAVING count(*) > 1
    ) THEN
        RAISE EXCEPTION 'Duplicate non-reversed transactions found';
    END IF;
END;
$preflight$;

DO $patch$
DECLARE
    v_definition text;
    v_checksum text;
    v_original text :=
        E'  select name\n  into v_payee_company_name';

    v_replacement text := $guard$
  if v_transaction.amount is null
     or v_milestone.amount is null
     or v_transaction.amount <= 0
     or v_milestone.amount <= 0 then
    raise exception 'Payment and milestone amounts must be positive';
  end if;

  if v_transaction.amount is distinct from v_milestone.amount then
    raise exception 'Payment amount must match milestone amount';
  end if;

  select name
  into v_payee_company_name$guard$;

BEGIN
    v_definition := pg_get_functiondef(
        'public.release_milestone_payment(uuid)'::regprocedure
    );
    v_checksum := md5(v_definition);

    IF v_checksum = 'e7efa5100beb3f4206291af54d49153a' THEN
        RAISE NOTICE 'Payment amount guards already installed';
    ELSIF v_checksum = 'c5ffa63caccde8c15fdbab180f590794' THEN
        v_definition := replace(v_definition, E'\r\n', E'\n');

        IF length(v_definition) -
           length(replace(v_definition, v_original, ''))
           <> length(v_original)
        THEN
            RAISE EXCEPTION 'Payment validation insertion point changed';
        END IF;

        EXECUTE replace(v_definition, v_original, v_replacement);
    ELSE
        RAISE EXCEPTION 'Unexpected payment function version: %', v_checksum;
    END IF;
END;
$patch$;

CREATE UNIQUE INDEX IF NOT EXISTS
    transactions_one_active_payment_per_milestone
ON public.transactions (milestone_id)
WHERE status <> 'reversed';

REVOKE EXECUTE ON FUNCTION public.release_milestone_payment(uuid)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.release_milestone_payment(uuid)
TO authenticated;

DO $verify$
BEGIN
    IF md5(pg_get_functiondef(
        'public.release_milestone_payment(uuid)'::regprocedure
    )) <> 'e7efa5100beb3f4206291af54d49153a'
    THEN
        RAISE EXCEPTION 'Unexpected secured function checksum';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_index i
        JOIN pg_class c ON c.oid = i.indexrelid
        WHERE i.indrelid = 'public.transactions'::regclass
          AND c.relname = 'transactions_one_active_payment_per_milestone'
          AND i.indisunique AND i.indisvalid AND i.indisready
          AND pg_get_indexdef(i.indexrelid) =
              'CREATE UNIQUE INDEX transactions_one_active_payment_per_milestone ON public.transactions USING btree (milestone_id) WHERE (status <> ''reversed''::transaction_status)'
    ) THEN
        RAISE EXCEPTION 'Unique payment index verification failed';
    END IF;

    IF has_function_privilege('anon',
        'public.release_milestone_payment(uuid)', 'EXECUTE')
       OR NOT has_function_privilege('authenticated',
        'public.release_milestone_payment(uuid)', 'EXECUTE')
    THEN
        RAISE EXCEPTION 'Payment execution permissions incorrect';
    END IF;
END;
$verify$;

COMMIT;
