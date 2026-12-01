# Bid financial integrity

## Owner-reported demo verification

Rollback-only tests verified effective client permissions, privileged zero and NaN amount rejection, eleven negative editing cases, five negative creation cases, legitimate editing and creation, and rejection of unrelated bidder edits, client-supplied submission timestamps, duplicate bids, awarded bid edits, unverified bidder edits and expired bid edits. The IT Equipment Supply bid temporarily changed from R8,500 to R8,600; one R9,000 submitted bid was temporarily created. Rollback restored R8,500 and four bids; the original open deadline and verified company status were preserved. Pothole Repair award remained R55,000.

Permanent installation: RLS enabled, two restrictive policies, one validated positive finite amount constraint, authenticated INSERT six of nine columns and UPDATE two of nine, direct status update and client submission timestamp insertion denied, anonymous INSERT/UPDATE denied, authenticated DELETE/TRUNCATE denied, one enabled identity trigger. Four tenders, four bids, six milestones, five transactions, 46 audit records and 27 news records preserved. Zero test bids, invalid bid amounts and invalid awarded relationships.

## Limits

The original identity trigger is unchanged. Sequential tests do not establish concurrency safety; bid edit/award races, expired and unverified bid submission tests, permanent cross-table award constraints, evidence attachment integrity, browser regressions and migration replay remain outstanding. The portable migration includes schema and security assertions, not fixture-specific test mutations. No production merge or new payment release.
