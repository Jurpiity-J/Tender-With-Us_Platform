# Audit permission and reserved event checkpoint

## Owner-reported demo installation and regression evidence

- Anonymous and authenticated roles previously had table INSERT, UPDATE, DELETE and TRUNCATE grants. The owner installed a permission patch revoking destructive writes from both client roles and anonymous INSERT, including separate column-level grants as applicable.
- A restrictive authenticated INSERT policy enforces actor identity and six explicitly allowed application action/table pairs.
- Permanent grant and policy verification passed: anon INSERT/UPDATE/DELETE/TRUNCATE false; authenticated INSERT true, UPDATE/DELETE/TRUNCATE false; service_role INSERT true; restrictive policy present.
- Rollback-only regression: six permitted action/table pairs inserted; nine reserved event types rejected; impersonation and incorrect action/table pairing rejected; both client TRUNCATE privileges absent. Exactly six temporary rows created.
- Final owner-reported counts: 46 total audit records, zero remaining test events, two historical payment release events.

## Scope and limitations

The six directly inserted application event types remain client assertions, not authenticated proof of their underlying operations. Arbitrary permitted event payloads and associations are not validated by this policy. Move event generation into atomic trusted business functions or triggers, then revoke client INSERT. Review trusted RPC authorization, service-role powers and historical event authenticity. The TRUNCATE tests verify permissions, not actual destructive execution. Unchanged counts do not independently certify historical record contents.

The migration includes a drop/recreate step for repeat installation, not independently replayed. No actual payment release or production merge occurred in this checkpoint.
