# Scanner status-transition checkpoint

## Owner-reported demo database verification

Rollback-only sequential tests passed: finalized document protected, pending scan processed, delayed clean result skipped, NULL status denied, anon/authenticated EXECUTE false, service_role EXECUTE true, exactly one automated audit entry. Installed function checksum `0a0ff0af12bad9f134bf2617c1c1434a` matches the tested function, SECURITY DEFINER true, empty search_path. One existing clean document preserved.

## Edge Function changes

The worker now handles skipped RPC results without reporting a successful clean/quarantined transition. All three direct metadata update paths use a shared conditional update requiring pending_scan, the observed scan_attempts and observed external analysis ID. No matching row returns skipped; database write errors are checked. This is a compare-and-set guard for the direct metadata writes, not a complete work-claim protocol.

## Limitations and deployment

Edge Function changes are draft source only and not deployed or runtime-tested. Actual concurrent-session tests, RPC-level analysis ID matching, worker claim/lease and duplicate external submissions remain outstanding. A manual review may still race with an external file upload; the public third-party scanning API must not be used with confidential documents without an approved privacy model. Do not invoke the real external scanner for these tests. Migration replay and CI remain unverified; migration accepts the original and installed checksums as a replay aid. No production merge, external scan or payment release.
