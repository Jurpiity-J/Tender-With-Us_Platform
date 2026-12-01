# Evidence relationship integrity

## Owner-reported demo verification

Existing clean PDF metadata matched the milestone, tender, submitter, storage object owner, MIME type and 131,772-byte size. Rollback-only tests passed valid composite reference, nonexistent document, wrong milestone, wrong submitter, null submitter, referenced metadata deletion and optional null reference cases. All test schema changes rolled back.

Permanent verification: nullable UUID evidence_document_id installed, three validated relationship constraints, anonymous and authenticated document DELETE denied, client evidence reference INSERT/UPDATE denied, both tables retain RLS. No backfill yet. Four tenders, four bids, one document, six milestones, five transactions, 46 audit and 27 news records preserved; original storage object retained.

## Storage configuration (dashboard operation, not migration)

Owner confirmed private tender-documents bucket, file_size_limit 10485760, and exact MIME set application/pdf, image/jpeg, image/png, image/webp, text/plain. Verify these settings separately in each environment. MIME and size checks do not replace content validation or scanning.

## Limits and deployment

Existing submission and review functions remain active; current reference remains optional and unpopulated until coordinated workflow activation. Composite FK protects relationship identity, not scan state, purpose, storage existence or concurrency. Wrong tender was not independently isolated in a negative test. Atomic submission, clean attachment review gate, legacy path removal, staged object cleanup, payment checks and browser regression remain outstanding. Migration ordering and independent replay remain outstanding. No payment release or production merge.
