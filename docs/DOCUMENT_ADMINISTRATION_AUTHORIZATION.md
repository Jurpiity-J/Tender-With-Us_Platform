# Document administration authorization checkpoint

## Owner-reported demo evidence

Original function checksum: `057c63e17ea63e1698f054249c911512`.

Rollback-only tests passed: unauthorized bidder denied; NULL status denied; quarantine reason required; authorized quarantine resets approval metadata; administrator approval restores clean status and clears rejection/quarantine timestamps; anon EXECUTE denied; exactly two review audit entries generated. Patched checksum: `988ee0ad051340da22ddeb923ef7e833`.

Permanent installation verified matching checksum, anon EXECUTE false, authenticated EXECUTE true, SECURITY DEFINER true, empty search_path, one existing document and one clean document retained. Function checks admin role internally, locks the document row and uses schema-qualified relations.

## Limitations

This does not establish actual file safety, historical scan authenticity or coordinated scanner/admin concurrency. Service-role scanner writes outside this RPC require separate examination. Browser review, scanner operation and migration replay remain unverified. The migration accepts both original and installed checksums to support replay; that variation has not been independently tested. No production merge or payment release.
