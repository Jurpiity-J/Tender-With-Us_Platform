# Document confidentiality checkpoint

## Owner-reported demo verification

- Private tender-documents bucket; RLS enabled on document metadata and storage objects.
- Removed unrestricted public clean-document metadata and storage SELECT policies.
- Installed authenticated clean-file SELECT policy using visible document metadata under RLS.
- Rollback-only role/claim tests passed for anonymous visitor (0 metadata/0 storage), owning sponsor (1/1), unrelated sponsor (0/0), uploader (1/1), and administrator (1/1).
- Permanent installation verified both public policies removed, replacement installed, bucket private, and one existing clean document preserved.

## Limitations and remaining work

- SQL visibility tests are not browser signed URL or download tests. Existing signed URLs may remain valid until expiry.
- The replacement depends on existing document metadata RLS and does not establish purpose-specific confidentiality or correct ownership of every document association.
- Tighten document metadata INSERT and UPDATE privileges and storage-path ownership, audit trusted event authenticity, verify scanner RPC permissions and prevent unsafe evidence workflow transitions.
- Winning-bidder access independently of uploader, scanner operation, browser download and migration replay remain unverified.
- The migration adds a drop/recreate step for the replacement policy to support replay; that variation has not been independently executed.
- No files deleted, no successful payment release, no production merge.
