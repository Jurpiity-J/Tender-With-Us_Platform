-- Owner-tested optional current evidence reference and relationship constraints.
BEGIN;
SET LOCAL lock_timeout = '5s';

REVOKE DELETE, TRUNCATE
ON TABLE public.documents FROM PUBLIC, anon, authenticated;

ALTER TABLE public.milestones ADD COLUMN evidence_document_id uuid;

ALTER TABLE public.documents
ADD CONSTRAINT documents_evidence_identity_key
UNIQUE (id, milestone_id, tender_id, uploaded_by);

ALTER TABLE public.milestones
ADD CONSTRAINT milestones_evidence_submitter_check
CHECK (evidence_document_id IS NULL OR submitted_by IS NOT NULL);

ALTER TABLE public.milestones
ADD CONSTRAINT milestones_current_evidence_fkey
FOREIGN KEY (evidence_document_id, id, tender_id, submitted_by)
REFERENCES public.documents (id, milestone_id, tender_id, uploaded_by)
ON DELETE NO ACTION;

DO $verify$
DECLARE
    v_role text;
    v_count integer;
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'milestones'
          AND column_name = 'evidence_document_id'
          AND data_type = 'uuid' AND is_nullable = 'YES'
    ) THEN
        RAISE EXCEPTION 'Required evidence reference column missing';
    END IF;

    FOREACH v_role IN ARRAY ARRAY['anon', 'authenticated']
    LOOP
        IF has_table_privilege(v_role, 'public.documents', 'DELETE')
           OR has_table_privilege(v_role, 'public.documents', 'TRUNCATE')
        THEN
            RAISE EXCEPTION 'Unsafe document destructive privilege: %', v_role;
        END IF;
        IF has_column_privilege(v_role, 'public.milestones', 'evidence_document_id', 'INSERT')
           OR has_column_privilege(v_role, 'public.milestones', 'evidence_document_id', 'UPDATE')
        THEN
            RAISE EXCEPTION 'Unsafe evidence reference write privilege: %', v_role;
        END IF;
    END LOOP;

    SELECT count(*) INTO v_count FROM pg_constraint
    WHERE convalidated AND (
        (conrelid = 'public.documents'::regclass
         AND conname = 'documents_evidence_identity_key' AND contype = 'u')
        OR (conrelid = 'public.milestones'::regclass
            AND conname = 'milestones_evidence_submitter_check' AND contype = 'c')
        OR (conrelid = 'public.milestones'::regclass
            AND conname = 'milestones_current_evidence_fkey' AND contype = 'f'
            AND confrelid = 'public.documents'::regclass)
    );
    IF v_count <> 3 THEN
        RAISE EXCEPTION 'Required evidence constraints missing';
    END IF;

    SELECT count(*) INTO v_count FROM pg_class
    WHERE oid IN ('public.documents'::regclass, 'public.milestones'::regclass)
      AND relrowsecurity;
    IF v_count <> 2 THEN
        RAISE EXCEPTION 'Evidence-related table RLS disabled';
    END IF;

    IF EXISTS (SELECT 1 FROM public.milestones WHERE evidence_document_id IS NOT NULL)
    THEN
        RAISE EXCEPTION 'Unexpected existing evidence reference';
    END IF;
END;
$verify$;
COMMIT;
