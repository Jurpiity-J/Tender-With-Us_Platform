# Tender completion authorization checkpoint

The owner reported applying the authorization patch in the demo Supabase database after a rollback-only behavioural test.

| Evidence | Result |
| --- | --- |
| Original function checksum | `13bce718a3e4ee77c7618fd1107cfaaf` |
| Initial structural dry run (included comments) | `07c39732cfbe1225a10e7fceba02c1fa` |
| Installed checksum | `59e5112b6420aaed0c9871c504358ffd` |
| Anonymous EXECUTE after installation | false |
| Authenticated EXECUTE after installation | true |
| Actor identity, sponsor ownership and verified company clauses | present |

## Rollback-only behavioural evidence

All seven owner-reported cases passed: anonymous EXECUTE denied; missing identity denied; bidder denied; administrator denied; unrelated sponsor denied; actor mismatch denied; authorized sponsor accepted. The authorized sponsor received success=true, completed=false, reason=Not all milestones are paid (0 of 2 paid). These are simulated SQL roles/claims, not end-to-end authentication tests.

## Remaining work

- Verify installed function behaviour and migration replay in an isolated database. The committed migration adds exact final checksum verification and an already-installed branch; those additions were not independently executed.
- Check RLS enablement, effective table/column grants, profile creation and company membership authorization, role helper functions and registration lifecycle.
- Exercise an unverified sponsor denial and eligible completion, including audit/news side effects, using isolated fixtures.
- Reconcile payment amounts and released transactions, protect against duplicate active payments, and coordinate tender/milestone lock ordering and allocation concurrency.
- Review privileged function search paths and schema grants.
- Complete controlled payment-release tests; no release was invoked in this checkpoint.
- Full schema and RLS source control, document scanner privacy and production approval remain outstanding.

This migration records the owner's reported demo database change. It is not a production authorization or a complete schema migration.
