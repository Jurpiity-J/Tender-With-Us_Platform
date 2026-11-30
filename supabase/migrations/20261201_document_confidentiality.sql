-- Record the owner-tested document confidentiality policies.
-- Existing private bucket and enabled RLS are prerequisites.
BEGIN;

DO $preflight$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM storage.buckets
        WHERE id = 'tender-documents' AND public = false
    ) THEN
        RAISE EXCEPTION 'Expected private storage bucket missing';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_class
        WHERE oid = 'public.documents'::regclass AND relrowsecurity
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_class
        WHERE oid = 'storage.objects'::regclass AND relrowsecurity
    ) THEN
        RAISE EXCEPTION 'Document or storage RLS is disabled';
    END IF;
END;
$preflight$;

DROP POLICY IF EXISTS "Public can view clean documents"
ON public.documents;

DROP POLICY IF EXISTS "Public can read clean tender documents"
ON storage.objects;

-- Recreate the named policy to support replay on the already-patched demo.
DROP POLICY IF EXISTS "Authorized users can read clean tender documents"
ON storage.objects;

CREATE POLICY "Authorized users can read clean tender documents"
ON storage.objects
FOR SELECT
TO authenticated
USING (
    bucket_id = 'tender-documents'
    AND EXISTS (
        SELECT 1
        FROM public.documents d
        WHERE d.bucket_id = objects.bucket_id
          AND d.storage_path = objects.name
          AND d.scan_status = 'clean'
    )
);

DO $verify$
BEGIN
    IF EXISTS (
        SELECT 1 FROM pg_policies
        WHERE (schemaname = 'public' AND tablename = 'documents'
               AND policyname = 'Public can view clean documents')
           OR (schemaname = 'storage' AND tablename = 'objects'
               AND policyname = 'Public can read clean tender documents')
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'storage' AND tablename = 'objects'
          AND policyname = 'Authorized users can read clean tender documents'
          AND cmd = 'SELECT'
          AND roles = ARRAY['authenticated']::name[]
    ) THEN
        RAISE EXCEPTION 'Document confidentiality policy verification failed';
    END IF;
END;
$verify$;

COMMIT;
