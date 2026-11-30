# Document metadata integrity checkpoint

## Owner-reported demo tests and installation

Rollback-only tests confirmed valid pending metadata INSERT, denial of direct UPDATE, unauthorized approval metadata, missing tender association and wrong quarantine path, rejection of duplicate references by the named unique index, preserved service_role scan_status UPDATE, and denied authenticated UPDATE and scan_result INSERT.

Permanent installation verified:
- legitimate file_name INSERT privilege true;
- authenticated direct UPDATE, approved_at INSERT and scan_result INSERT privileges false;
- scanner scan_status UPDATE true;
- restrictive milestone evidence metadata policy installed;
- unique index on (bucket_id, storage_path) verified by definition;
- one existing clean document preserved.

The policy limits direct authenticated uploads to the awarded bidder's milestone evidence with matching tender/milestone and caller-owned quarantine path. Other purposes require separate authorized workflows. Administrator direct UPDATE is intentionally removed; review uses the existing SECURITY DEFINER RPC.

## Limitations

SQL tests used temporary metadata, not actual file uploads. Storage-object existence and ownership verification, direct DELETE/TRUNCATE privilege review, browser upload/download, scanner operation, administrative review regression, purpose-specific read access, evidence lifecycle and concurrency remain outstanding. The index and policy replay handling and exact index-definition assertion are repository additions not independently replayed. No production merge or payment release.
