# Tender-With-Us — Project Status

Last updated: 1 December 2026

## State

**Engineering stabilization in progress. Not verified production-ready.**

## Code present in the repository

- [x] Public tender and company routes
- [x] Auth/register UI and Supabase Auth calls
- [x] Sponsor and bidder form/action flows
- [x] Admin company/document UI and action flows
- [x] Deno file scanning function
- [ ] Reproducible schema/migrations and RLS policies in source control
- [ ] End-to-end evidence for database-dependent workflows
- [ ] Security/privacy decision on third-party document scanning
- [ ] Production deployment approval

## Work tracking

| Item | Status | Notes |
| --- | --- | --- |
| Repository discovery and baseline | Completed | Next.js 16, 399 installed packages, source and script inventory |
| `SEC-01`, `SEC-04` action safety | Partially completed | Admin roles and enums checked; sponsor ownership and bidder-award checks added to award/review/payment/evidence actions; dashboard redirects validated; database RPC authorization remains unverified |
| `BUILD-01` type/build | Completed for Next.js | Deno function excluded from Next TypeScript project; separate Deno validation pending |
| `BUILD-02` lint | Completed | Removed eight `any` lint errors, unused import, and handled previously ignored flag errors |
| `TEST-01` unit tests | Partially completed | Eight unit tests pass; Supabase role/RLS integration tests remain |
| `OPS-01` environment/docs | Partially completed | `.env.example` and setup/readiness notes added; full DB setup still blocked |
| Upload format validation | Completed at code level | Extension/MIME/header checks, 10MiB file limit and updated Next multipart allowance; integration testing pending |
| `DEP-01` vulnerable dependencies | Completed locally | Next.js and ESLint config upgraded to 16.4.6; compatible lockfile fixes applied; production `npm audit` reports 0 vulnerabilities |
| PR quality gate | Added locally | GitHub Actions workflow for tests, lint, type-check and build; first remote run not yet observed |
| `SEC-02` database authorization audit | Blocked | No SQL migrations in repo; obtain schema and isolated test DB |
| Table-only schema review | In progress | Owner supplied ten table definitions; structural findings in `docs/DATABASE_AUDIT.md`; RLS, functions, storage settings and enum definitions remain unknown |
| `SEC-03` VirusTotal privacy review | Blocked | Owner decision needed before production processing |
| `DATA-01` to `DATA-03` integrity | Blocked | Requires reviewed DB schema and integration environment |
| UX, performance, deployment | Pending | After security/data gates |

## Verification baseline

| Command | Baseline result |
| --- | --- |
| `npm ci --no-audit --no-fund` | Passed; 399 packages installed |
| `npm run lint` | Failed: 8 errors (`any`) + 1 unused import warning |
| `npx tsc --noEmit` | Failed: Deno imports/types in Next.js project |
| `npm run build` | Failed type-check after successful code compilation |

## Latest local verification (repository-only)

| Command | Latest result |
| --- | --- |
| `npm test` | **Passed: 8/8** (redirect/status validation and upload format checks) |
| `npm run lint` | **Passed: 0 errors** |
| `npx tsc --noEmit` | **Passed** |
| `npm run build` | **Passed:** production build compiled and all routes built |
| `npm audit --omit=dev --audit-level=moderate` | **Passed: 0 reported vulnerabilities** |

These results do not prove live Supabase role security, scanner behavior or
end-to-end tender workflows. Those remain release blockers.

Update this file after each engineering checkpoint; record only checks actually executed.

## 30 November 2026 — PR #14 acceptance checkpoint

See [Help Centre and public API acceptance](docs/HELP_API_ACCEPTANCE.md) for the owner's manual preview testing evidence. The previous preview passed the tracked functional checks; this does not establish database-level authorization. UI refinements are on the existing draft branch; fresh CI and browser regression checks remain required. Payment-release testing remains paused. No production merge or database changes were performed in this checkpoint.

## 1 December 2026 — Tender completion authorization checkpoint

PR #14 manual regression and public API cross-role checks passed per owner; exact preview CI and Vercel succeeded. Payment testing resumed for read-only inspection. Owner installed a targeted completion authorization guard after seven rollback-only behaviour cases passed. See [completion authorization checkpoint](docs/TENDER_COMPLETION_AUTHORIZATION.md). The new migration records the demo fix; replay not independently tested. Company membership/RLS enablement, amount integrity, concurrency and controlled payment release remain pending. No production merge or payment release.

## 1 December 2026 — Registration authorization checkpoint

Owner verified all eight inspected tables have RLS enabled and installed the tested one-time registration RPC and direct profile write restrictions. Sponsor, bidder and public-user SQL-role regression checks passed; seven original profiles retained, no test fixtures remaining. See [registration authorization](docs/REGISTRATION_AUTHORIZATION.md). Browser signup/email confirmation, simultaneous registration, broader company authorization and migration replay remain unverified. Proceed to payment amount and concurrency integrity; no payment released or production merge.

## 1 December 2026 — Payment amount and uniqueness checkpoint

Owner installed and verified the tested release-time positive/matching amount guards and partial unique index for non-reversed payments. Duplicate insertion and invalid amount calls rejected in rollback-only tests. Demo R12,000 payment remains pending and milestone verified. See [payment integrity](docs/PAYMENT_INTEGRITY.md). Migration replay, evidence lifecycle authorization, nullability review, concurrency and successful release testing remain pending. No production merge or payment release.

## 1 December 2026 — Document confidentiality checkpoint

Owner installed the tested removal of public clean-document access and authenticated storage SELECT policy based on metadata RLS. Five role visibility tests passed in rollback-only simulation; one existing clean document preserved. See [document confidentiality](docs/DOCUMENT_CONFIDENTIALITY.md). Metadata write integrity, purpose-specific access, scanner and browser downloads, audit authenticity, evidence lifecycle and concurrency remain outstanding. No payment release or production merge.

## 1 December 2026 — Scanner RPC authorization checkpoint

Owner revoked anon/authenticated execution of the scan-result SECURITY DEFINER RPC and preserved service_role execution. Original function checksum and one clean document retained. See [scanner authorization](docs/SCANNER_AUTHORIZATION.md). This is a permission-only fix; scanner endpoint authorization, actual scanner regression, metadata writes, audit authenticity, evidence lifecycle and concurrency remain outstanding. No payment release or production merge.

## 1 December 2026 — Document metadata integrity checkpoint

Owner installed tested restricted column INSERT permissions, revoked direct client UPDATE, added unique storage reference index and restrictive awarded-bidder milestone evidence INSERT policy. Nine rollback-only and nine permanent checks passed; existing clean document preserved and scanner UPDATE permission retained. See [document metadata integrity](docs/DOCUMENT_METADATA_INTEGRITY.md). Other document purposes require separate authorization; storage-object validation, DELETE/TRUNCATE grants, admin review, audit authenticity, scanner operation and evidence lifecycle remain outstanding. No production merge or payment release.

## 1 December 2026 — Document administration authorization checkpoint

Owner installed the tested admin review RPC hardening: explicit NULL status validation, quarantine reason requirement, row lock, approval metadata consistency, empty search_path and restricted execution. Eight rollback-only checks and permanent checksum/permission verification passed; one clean document retained. See [document administration](docs/DOCUMENT_ADMINISTRATION_AUTHORIZATION.md). Scanner concurrency and direct scanner writes, audit authenticity, evidence lifecycle and payment release remain outstanding. No production merge or payment release.

## 1 December 2026 — Scanner status-transition checkpoint

Owner verified installed scanner RPC locks pending document rows and skips finalized records, with matching checksum, service-only execution and one existing clean document retained. Draft Edge Function source handles skipped results and guards all direct metadata updates with pending status and observed attempt/analysis state. See [scanner status transitions](docs/SCANNER_STATUS_TRANSITIONS.md). Edge Function not deployed or runtime-tested; concurrent sessions, worker leases, RPC analysis ID checks, external scanner privacy and migration replay remain outstanding. No production merge or payment release.

## 1 December 2026 — Audit permission and reserved event checkpoint

Owner installed verified destructive audit permission restrictions and restrictive direct application event allowlist. Six compatible action/table pairs accepted, nine reserved pairs rejected, actor impersonation and invalid pairing denied; six temporary test rows rolled back. Final counts 46 existing audit events, zero test events, two historical payment release events. See [audit event integrity](docs/AUDIT_EVENT_INTEGRITY.md). Six client-asserted event types remain forgeable and require atomic trusted generation; historical authenticity, trusted RPC review, migration replay and evidence/payment lifecycle remain outstanding. No production merge or payment release.

## 1 December 2026 — Platform-wide client TRUNCATE protection

Owner verified all ten public application tables have RLS enabled and neither anon nor authenticated has TRUNCATE permission. Nine previously exposed tables now protected in addition to audit_log. Post-install baseline 115 records across ten tables. See [platform-wide TRUNCATE protection](docs/PLATFORM_TRUNCATE_PROTECTION.md). Other direct write permissions, default privileges, evidence lifecycle, concurrency and migration replay remain outstanding. No actual TRUNCATE, production merge or payment release.

## 1 December 2026 — Milestone trigger dependency correction

Owner corrected the milestone amount validation trigger's unqualified table references after the evidence submission dry run exposed an empty-search-path dependency. Rollback-only valid update and excessive allocation rejection passed; installed checksum 3bfcc6105f95995c5b5781202579be98, SECURITY INVOKER retained, one enabled trigger, six milestones, five transactions and 46 audit records. See [milestone trigger correction](docs/MILESTONE_TRIGGER_SEARCH_PATH.md). Evidence submission tests must be rerun. Allocation concurrency, RLS visibility, positive amount validation, migration ordering/replay remain outstanding. No production merge or payment release.

## 1 December 2026 — Evidence submission authorization checkpoint

Owner verified eleven rollback-only submission checks and permanent installation checksum 152b2a4ceec5587bad887478928bfc84, restricted anonymous execution and empty search_path. Baseline retained six milestones, five transactions, 46 audit and 27 news events. See [evidence submission authorization](docs/EVIDENCE_SUBMISSION_AUTHORIZATION.md). Sponsor review, evidence attachment integrity, direct tender state transitions, financial concurrency and migration ordering/replay remain outstanding. No production merge or payment release.

## 1 December 2026 — Evidence review authorization checkpoint

Owner installed tested review RPC guards, checksum f9ac90e34e0f540d945f9a44d3f37858, anon denied, authenticated retained, empty search_path. Rollback-only sponsor review and pending payment creation verified amount, sponsor, payee, approving actor, single transaction and audit/news events; baseline restored and permanent installation preserved six milestones, five transactions, 46 audit and 27 news events. See [evidence review authorization](docs/EVIDENCE_REVIEW_AUTHORIZATION.md). Additional negative cases, direct tender writes, allocation, evidence attachment, concurrent financial operations and migration ordering/replay remain outstanding. No production merge or payment release.

## 1 December 2026 — Direct tender lifecycle protection

Owner verified rollback-only direct state-transition and protected-column tests plus valid draft creation/publication. Permanent verification: two restrictive policies, RLS true, authenticated INSERT 12/16 and UPDATE 2/16, direct award columns and anonymous writes blocked, authenticated DELETE/TRUNCATE denied. Baseline four tenders, four bids, six milestones, five transactions, 46 audit and 27 news records preserved. See [tender lifecycle protection](docs/TENDER_LIFECYCLE_PROTECTION.md). Client publication timestamp, atomic audit/news, additional negative tests, milestone/bid integrity, concurrency and migration ordering/replay remain outstanding. No production merge or payment release.

## 1 December 2026 — Milestone allocation integrity checkpoint

Owner verified authenticated allocation regression and independent privileged zero amount/sequence CHECK tests, then installed the patch. Trigger checksum d595b589c308ac3c04593432dc4b8222; one restrictive creation policy, two validated constraints, authenticated INSERT 7/17 and UPDATE 0/17, anonymous writes and authenticated DELETE/TRUNCATE blocked. Baseline four tenders, four bids, six milestones, five transactions, 46 audit and 27 news events retained; Pothole allocation R34,000 and no test milestones. See [milestone allocation integrity](docs/MILESTONE_ALLOCATION_INTEGRITY.md). Bid integrity, evidence attachment, broader negative tests, coordinated concurrency and migration ordering/replay remain outstanding. No production merge or payment release.

## 1 December 2026 — Bid financial integrity checkpoint

Owner verified rollback-only submission and editing regression including privileged zero/NaN checks, then installed the patch. Two restrictive policies, one validated amount constraint, authenticated INSERT 6/9 and UPDATE 2/9, client status updates and supplied submission timestamps blocked, anonymous writes and authenticated DELETE/TRUNCATE denied. Existing identity trigger enabled. Four tenders, four bids, six milestones, five transactions, 46 audit and 27 news records retained. IT Equipment R8,500 and Pothole R55,000 preserved; no test bids, invalid amounts or invalid awarded relationships. See [bid financial integrity](docs/BID_FINANCIAL_INTEGRITY.md). Evidence attachment, concurrent bid/award and other financial locking, additional negative cases, migration ordering/replay and browser regressions remain outstanding. No production merge or payment release.

## 1 December 2026 — Evidence relationship integrity checkpoint

Owner verified rollback-only composite reference tests and installed nullable evidence_document_id, three validated constraints, document DELETE/TRUNCATE restrictions and protected reference permissions. Both tables retain RLS, no backfill yet. Baseline four tenders, four bids, one document, six milestones, five transactions, 46 audit and 27 news records and original storage object preserved. Bucket confirmed private, 10 MiB, five approved MIME types; dashboard configuration is separate from migrations. See [evidence relationship integrity](docs/EVIDENCE_RELATIONSHIP_INTEGRITY.md). Atomic submission, review gate, backfill, legacy cutover, orphan cleanup, payment checks and migration replay remain outstanding. No production merge or payment release.

## 1 December 2026 — Atomic evidence staging and app preparation

Owner verified V2 submission, forced failure and successful retry, and review gate tests. Both exact functions installed inactive (submission 9dc6a54c8308bcc30f0c0b66cf08431f, guard 218e447544e3f3f926d3bba322c120ba); no API execution, no active trigger or linked documents. Legacy paths unchanged; baseline retained. Draft app integration behind server-only MILESTONE_EVIDENCE_V2_ENABLED=false stages files before V2, avoids fallback and separate attachment audit, and shows advisory sponsor review gate. See [cutover plan](docs/ATOMIC_EVIDENCE_CUTOVER.md). Exact staged migration capture, CI, coordinated cutover and browser tests pending. No activation, deployment configuration change, payment release or production merge.

## 1 December 2026 — Exact staged evidence migration captured

Both exported definitions independently matched the reported MD5 after restoring PostgreSQL's LF header/footer and CRLF stored function body. Migration reconstructs those body line endings explicitly and checks both installed definitions, prerequisites and inactive ACLs. Not independently replayed. Cutover inspection found one unambiguous current clean legacy attachment; existing audit allowlist includes obsolete attachment event, authenticated document metadata INSERT remains 13 columns. No activation, payment release or production merge.

## 1 December 2026 — Demo evidence cutover activated

Owner-reported rollback-only integrated cutover passed, including five preserved direct audit action pairs, V2 text submission, historical attachment preservation, blocked pending review, clean review and temporary pending payment restoration. Permanent verification matched all 21 fields: authenticated V2 enabled, legacy disabled, direct guard execution disabled, one active verification trigger, one linked clean document, zero authenticated document INSERT columns, obsolete audit event denied, all original record counts and storage object preserved. Vercel preview readiness owner confirmed, branch-specific feature flag must now be set true and redeployed. Browser tests, payment-time evidence revalidation, orphan cleanup, audit authenticity and coordinated concurrency remain outstanding. No production merge or payment release. Migration generalizes the demo-specific backfill and aborts on ambiguous/invalid current attachments; independent migration replay is still required.

## 1 December 2026 — Payment-time evidence validation installed

Owner confirmed V2 preview activation, existing current-submission label and approved PDF opening. Created dedicated R100 demo milestone; bidder submission and clean status verbally confirmed, but latest inventory contains only one document, not the expected two. Reconcile demo milestone and attachment before claiming end-to-end attachment registration. Automated scanner verification and pending/quarantine browser tests deferred.

Step 100 rollback-only shared validator tests passed 12/12, including blocked pending/quarantined/rejected/missing-storage/size/MIME/unlinked evidence and eligible clean and historical no-attachment payments intercepted before release. Rollback restored original functions and fixture. Step 101 permanent checksums matched helper 1223bee009c7b10550d8a65ef0b9c5f2, verification 842f82bfbce3e3078a2de263037162ac, release 2c9718ef64c67919e0612469480ea6e8. Internal API execution denied, authenticated payment RPC retained, one active verification trigger. Reported inventory: 7 milestones, 1 document, 5 transactions (3 pending, 2 historical released totaling R699000), 49 audit, 27 news. No new payment release. Repository migration reproduces function changes and checksum/ACL assertions; independent replay still required. Payment search path, direct transaction grants/RLS, coordinated concurrency, file-content integrity, cleanup and audit authenticity remain outstanding. No production merge.

## 1 December 2026 — Direct transaction write protection installed

Step 104 rollback-only tests passed 13/13: six direct client write denials, four invalid amount rejections, authorized temporary sponsor review, financial ACL checks and complete transaction row preservation. Step 105 permanent verification matched all 18 fields: RLS enabled, eight client write privileges absent, authenticated SELECT and both financial RPCs retained, positive finite amount constraint validated, unique active-payment protection intact. Five transactions (three pending, two historical released totaling R699000), no new releases. Service-role grants and SELECT policies unchanged. Migration replay not independently tested. Demo discrepancy resolved: newly created Road Repair sequence 3 is phase1, R10000, pending, no attachment or submission date; leave untouched. Proposed R100 attachment test did not occur and browser evidence tests remain deferred. Payment search-path hardening, cross-table integrity, concurrency and role-specific read tests remain outstanding. No production merge.

## 1 December 2026 — Financial RPC search-path hardening installed

Step 107 financial relationship audit found zero discrepancies across five transactions. Step 108 rollback-only tests passed 10/10: hardened configuration, historical and linked clean payment eligibility intercepted before release, incomplete and completed tender handling, authorized completion write path restored, bidder and actor impersonation denials, and state preservation. Step 109 permanent verification matched all 20 fields, payment checksum 4face14d6869c9f8e4254766e7726ad3 and completion checksum d4bc34b08677388412d6c1e6a02001ff. Both SECURITY DEFINER functions now use empty search paths; authenticated and service-role execution retained, anonymous denied. Evidence revalidation and direct transaction restrictions preserved. Baseline 5 transactions (3 pending, 2 historical releases totaling R699000), 7 milestones, 1 document, 49 audit events, 27 news events, 1 completed tender. No new releases or production merge. Migration reproduces tested function transformations and preservation checks; replay not independently tested. Role/company helper hardening, transaction reconciliation on completion, cross-table constraints and coordinated concurrency remain outstanding.

## 1 December 2026 — Authorization helper search-path hardening installed

Step 111 anonymous helper test returned NULL role and company. Inventory found 27 dependent authenticated RLS policies over 10 relations. Step 112 rollback-only tests verified all eight identities (seven profiles plus anonymous), 80 exact SELECT visibility comparisons, unchanged function properties and ACLs, and successful rollback. Step 113 permanent verification matched all 19 fields: company helper checksum 3b4d3296d36ab5df81ed5fb7e936a25f, role helper 3640c306c8ceb356f765574dc750f025, both empty search paths, existing anon/authenticated/service-role execution and volatility preserved. Current inventory seven profiles, five companies, four tenders, five bids, seven milestones, one document, five transactions, 49 audit events, 27 news events. Additional IT Equipment Supply bid 6e01a731-a3cd-42b2-8fd6-1e6cd6ad871c (MR PRICEs, R10000, submitted) matches company and actor role and predates deadline. Company now verified; review authorization history separately. Existing SELECT visibility preserved, not a comprehensive policy correctness or write regression test. Migration replay not independently tested. No production merge or payment release.

## Tender completion financial reconciliation installed

Step 115 inventory: all seven milestones and three awarded tenders reconciled. MR PRICEs audit records a pending-to-verified change by an actor currently admin; administrative RPC authorization not independently verified. Step 116 rollback-only tests passed 11/11, including seven payment defects, incorrect awarded bid status, valid/repeated completion, incomplete tender and six full table checksums. Step 117 permanent verification matched all 22 fields. Completion checksum 62324f336dbb12fd76bd0fee194af98e; payment checksum unchanged 4face14d6869c9f8e4254766e7726ad3. Existing security properties and permissions retained. Five transactions: three pending, two historical released totaling R699000; one completed tender, four tenders, five bids, seven milestones, one document, 49 audit events, 27 news events. No new payment releases or production merge. Unmatched-transaction and aggregate-total rejection branches not independently exercised; already completed tenders return early; cross-table constraints, coordinated concurrency, migration replay and current CI remain outstanding.
