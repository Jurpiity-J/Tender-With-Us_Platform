# Registration and company membership authorization

## Owner-reported evidence (demo Supabase)

- RLS enabled on all eight inspected tables. RLS not forced.
- Original registration function checksum: `a1abac6e8d06b1a23bc5fac85cab31de`.
- Installed and dry-run checksum: `8277b8f4293dc56ab38e8dacd293497b`.
- Anonymous execution denied; authenticated execution retained.
- Effective authenticated profile INSERT/UPDATE privileges removed, including column-level grants; old direct INSERT policy removed in installation script.
- Registration remains SECURITY DEFINER with empty search_path and qualified application tables/types.
- Seven pre-existing profiles retained (two admins, two sponsors, three bidders); zero temporary test accounts/companies after installation.

## Behaviour testing

Rollback-only synthetic SQL-role/JWT-claim tests passed for sponsor, bidder and public-user registration, invalid role, repeated registration, existing sponsor/admin role preservation, pending company creation and direct unauthorized company association denial.

An earlier regression attempt reported a direct INSERT unexpectedly succeeding. The exact cause was not independently established. A self-contained rollback-only rerun asserted the effective authenticated role, identity and revoked privileges before testing, and all seven reported regression checks passed. Permanent installation was separately verified by the owner.

## Remaining verification

- Replay this repository migration in an isolated database; its allowance for the installed checksum was added for repeatability and has not independently been tested.
- Verify simultaneous registration and the complete browser signup/email-confirmation/recovery lifecycle.
- Audit remaining RPCs, company creation/verification permissions and other possible membership modification paths. This patch closes the inspected direct profile creation and registration overwrite paths; it does not prove all membership paths secure.
- Continue payment integrity, concurrency and tender completion checks. No payment release was invoked.
- Full schema bootstrap, broader RLS/function grants, scanner privacy and production approval remain outstanding.
