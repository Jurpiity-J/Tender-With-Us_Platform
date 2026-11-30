# Payment amount and uniqueness safeguards

## Demo database evidence reported by the owner

- Original release function checksum: `c5ffa63caccde8c15fdbab180f590794`.
- Tested and installed checksum: `e7efa5100beb3f4206291af54d49153a`.
- Release rejects null, nonpositive and mismatched payment/milestone amounts.
- Partial unique index: `transactions_one_active_payment_per_milestone` on `milestone_id` where status is not reversed.
- Anonymous execution denied; authenticated execution retained.
- Rollback-only duplicate insert rejected by the named unique index.
- Rollback-only authorized sponsor calls with a mismatched amount and zero amount rejected with the expected errors.
- The demo Pothole Repair payment and milestone both remained R12,000, payment pending and milestone verified after installation. No successful release was attempted.

## Limitations and remaining work

- The repository migration includes repeat-install handling and exact index-definition verification not independently replayed. It deliberately does not depend on demo record IDs.
- Verify nullability of status and milestone_id; the partial index does not cover null statuses or prevent multiple null milestone IDs.
- The amount guard operates at release time, not on every write.
- Evidence submission/review authorization, document linkage, null decision validation, active tender status and consistent row locking remain outstanding.
- Test concurrent operations, successful release and completion, audit/news side effects and negative authorization cases in isolation.
- No production approval or merge.
