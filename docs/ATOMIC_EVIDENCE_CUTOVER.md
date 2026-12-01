# Atomic evidence workflow cutover (staged)

## Verified demo database state

Owner-reported rollback tests verified atomic submission V2 (9dc6a54c8308bcc30f0c0b66cf08431f), including failure after document, milestone, audit and news writes and a successful retry. Review gate (218e447544e3f3f926d3bba322c120ba) passed seven rejection scenarios and three positive scenarios, including rejection without payment. Both functions installed with SECURITY DEFINER, empty search_path, no anon/authenticated/service_role EXECUTE, no active trigger or backfill. Legacy submission (152b2a4ceec5587bad887478928bfc84) and review (f9ac90e34e0f540d945f9a44d3f37858) unchanged. All baseline records and original clean PDF preserved.

## Application preparation

Server-only MILESTONE_EVIDENCE_V2_ENABLED defaults false. When true, validate and stage optional file without upsert, then invoke V2 once with storage path; no direct metadata insert or client attachment audit event. A failed/ambiguous response never falls back to legacy or automatically deletes the file. User checks milestone status before retry. Sponsor UI disables verification on missing references, unclean/inaccessible current attachments or query failure, and leaves rejection available. UI is advisory; database enforcement is mandatory.

## Cutover requirements (not executed)

Capture exact installed function definitions into versioned migration and verify replay. Confirm target deployment and environment; stop/disable legacy write clients sharing the demo database or accept a planned maintenance window. In one tested transaction, link unambiguous current legacy attachments, activate verification trigger, grant authenticated V2 execution, revoke legacy RPC and direct metadata INSERT grants and remove client attachment audit allowance without disrupting other audited actions. Do not turn the flag on until database cutover; older deployments will no longer submit evidence after cutover. Validate text-only, attachment, pending scan, approved/rejected paths in target preview. Never release real payments for testing. Scanner remains separately configured; do not send real files to external scanning providers without approval.

Orphan staged files require controlled Storage API cleanup, including grace period and race-safe registration check; do not delete on ambiguous RPC failure. Cross-function financial locking, payment-time evidence revalidation, replay and browser QA remain open. No production merge. This commit prepares code; CI and deployed behavior are not yet verified.

## Exact migration capture

`supabase/migrations/20261201_atomic_evidence_staging.sql` reconstructs stored CRLF body line endings explicitly; independently matched both exported function definition checksums. Migration replay and CI remain unverified. Bucket settings remain a separate prerequisite. The migration stages both functions without client access or trigger activation.

## 1 December 2026 — Demo evidence cutover activated

Owner-reported rollback-only integrated cutover passed, including five preserved direct audit action pairs, V2 text submission, historical attachment preservation, blocked pending review, clean review and temporary pending payment restoration. Permanent verification matched all 21 fields: authenticated V2 enabled, legacy disabled, direct guard execution disabled, one active verification trigger, one linked clean document, zero authenticated document INSERT columns, obsolete audit event denied, all original record counts and storage object preserved. Vercel preview readiness owner confirmed, branch-specific feature flag must now be set true and redeployed. Browser tests, payment-time evidence revalidation, orphan cleanup, audit authenticity and coordinated concurrency remain outstanding. No production merge or payment release. Migration generalizes the demo-specific backfill and aborts on ambiguous/invalid current attachments; independent migration replay is still required.
