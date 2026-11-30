# Direct tender lifecycle protection

## Owner-reported demo verification

Initially authenticated clients had INSERT and UPDATE on all 16 tender columns. Existing draft update RLS lacked a post-update lifecycle restriction. The current application creates drafts directly and publishes using status and published_at. This patch preserves those two paths only.

Rollback-only regression: valid draft creation and publication succeeded. Direct awarded creation, direct awarded/completed/in_progress transitions, manipulation of awarded_bid_id, id, creator, company and created_at, publication without timestamp, unrelated sponsor publication and modification of published tenders were blocked. One temporary tender was rolled back; four tenders, four bids, six milestones, five transactions, 46 audit events and 27 news events remained; no drafts or test tenders remained.

Permanent verification: RLS true, two restrictive policies, 12 INSERT and two UPDATE columns for authenticated, direct award INSERT/UPDATE false, anonymous INSERT/UPDATE false, authenticated DELETE/TRUNCATE false. All six record counts matched baseline.

## Limitations

Publication timestamp is still client-supplied; publication and its audit/news events are not atomic. No direct draft editing is permitted. Unverified sponsor, expired publication, zero-value creation and browser regressions require individual testing. Awarded bid relationship constraints, bid integrity, milestone allocation and coordinated locking remain outstanding. Migration replay has not been independently verified. No production merge or payment release.
