# Milestone allocation integrity

Owner-reported demo verification: original trigger checksum `3bfcc6105f95995c5b5781202579be98`; tested and installed checksum `d595b589c308ac3c04593432dc4b8222`.

Rollback-only authenticated sponsor tests confirmed full visibility of the selected tender's R34,000 allocation, valid R1,000 pending creation, and rejection of zero/negative amounts and sequences, duplicate sequences, excess allocation, direct verified creation, approval metadata insertion and direct amount update. One temporary milestone increased allocation to R35,000 and was rolled back. Initial SQLSTATE expectations were corrected to RLS 42501 without weakening protections.

Independent privileged zero amount and zero sequence tests passed against the named CHECK constraints. Permanent verification: RLS true, one restrictive policy, two validated constraints, authenticated INSERT 7/17 and UPDATE 0/17, anonymous INSERT/UPDATE and authenticated DELETE/TRUNCATE denied. Four tenders, four bids, six milestones, five transactions, 46 audit and 27 news records retained; Pothole allocation R34,000; no remaining test milestones.

The portable migration omits fixture-specific privileged inserts but retains schema and security assertions. Replay not independently verified. Trigger remains SECURITY INVOKER and sequential; broader RLS visibility, nonfinite and cross-tender negative tests, unverified sponsor rejection, bid integrity and coordinated concurrency remain outstanding. No production merge or payment release.
