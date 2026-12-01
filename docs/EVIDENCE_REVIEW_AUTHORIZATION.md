# Milestone evidence review authorization

## Owner-reported demo evidence

Original checksum: `87c4d62647ace75067d4dd5ce7684ebf`. Tested and installed checksum: `f9ac90e34e0f540d945f9a44d3f37858`. Requires trigger checksum `3bfcc6105f95995c5b5781202579be98`.

Rollback-only tests blocked bidder and unrelated sponsor, NULL decision, missing rejection reason and repeated verification; valid rejection and verification succeeded. Temporary R400,000 pending transaction matched milestone amount, sponsor, payee and approving actor. One transaction, audit and news event were created during the retained positive test; rejection was independently undone within a subtransaction. Rollback restored submitted milestone, zero active payments for that milestone, five transactions, 46 audit records and 27 news events.

Permanent installation: checksum matched, anon EXECUTE false, authenticated EXECUTE true, SECURITY DEFINER true, empty search_path, six milestones, five transactions, 46 audit and 27 news events.

## Limitations

Additional guards (inactive tender, cross-tender awarded bid, nonpositive amount, unverified recipient, rejection with existing payment) require individual negative tests. No simultaneous review test or clean-document enforcement yet. Tender direct writes, allocation integrity, consistent locking, payment release and migration replay remain outstanding. Repository migration accepts original or installed checksum; repeat application not independently tested. No production merge or new payment release.
