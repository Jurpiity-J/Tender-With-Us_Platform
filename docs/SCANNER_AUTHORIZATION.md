# Scanner RPC authorization checkpoint

## Finding and owner-reported installation

The SECURITY DEFINER function record_document_scan_result previously had EXECUTE permission for anon, authenticated and service_role, with no internal caller authorization. Ordinary callers could potentially alter scan status and automated scan audit records. No exploitation was tested or established.

The owner applied and verified a narrow permission-only patch in the demo database:

- Function checksum unchanged: `355dee851f660aae6ff0d4f3f08cef26`.
- Effective anon and authenticated execution privileges false.
- Effective service_role execution privilege true.
- One existing document and one clean document retained.

The scanner Edge Function uses a service-role client. This permission check does not establish actual scanner operation or authenticity of existing scan results. No scanner invocation or document content disclosure occurred during this checkpoint.

## Remaining work

Review scanner endpoint authorization, service-role access, status transitions and concurrent review/scan behaviour; secure document metadata insert/update paths and audit event authenticity; verify browser and scanner operations without exposing real documents to an external scanning service. Migration replay, historical scan authenticity and third-party scanner privacy decisions remain outstanding.
