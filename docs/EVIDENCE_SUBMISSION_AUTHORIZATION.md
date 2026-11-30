# Milestone evidence submission authorization

## Owner-reported demo evidence

Original checksum: `161a642a99513575f7fd1025e18f049b`. Tested and installed checksum: `152b2a4ceec5587bad887478928bfc84`. Requires milestone trigger correction `3bfcc6105f95995c5b5781202579be98`.

Rollback-only tests passed: unverified company, sponsor, unrelated bidder, non-HTTPS link, short summary and repeated sequential submission rejected; valid winning-bidder submission succeeded; anonymous execution denied; one audit and one news event created temporarily. Rollback restored submitted R400,000 milestone, verified bidder company, 46 audit events, 27 news events and five transactions.

Permanent installation verified exact tested checksum, anon EXECUTE false, authenticated EXECUTE true, SECURITY DEFINER true, empty search_path, six milestones, five transactions, 46 audit events and 27 news events.

## Scope and limitations

The function checks verified bidder identity, winning bid/tender relationship, active tender status, absence of an active payment and optional HTTPS URL shape. URL shape is not a guarantee of destination safety. The tests are sequential, not concurrent; atomic file attachment, evidence safety enforcement, sponsor review authorization, financial locking and direct tender state transitions remain outstanding. Additional negative cases for cross-tender awards and active payments are untested. This migration accepts either original or installed checksum; replay has not been independently verified. No production merge or payment release.
