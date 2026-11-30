# Platform-wide client TRUNCATE protection

## Owner-reported demo verification

Nine of ten inspected public application tables had effective anon and authenticated TRUNCATE privileges despite enabled RLS. Audit log had already been protected. The owner revoked TRUNCATE from PUBLIC, anon and authenticated on all ten tables and verified that RLS remains enabled and neither client role has effective TRUNCATE permission on any of them.

Record baseline after installation:

| Table | Count |
|---|---:|
| audit_log | 46 |
| bids | 4 |
| companies | 5 |
| documents | 1 |
| flags | 10 |
| milestones | 6 |
| news_feed | 27 |
| profiles | 7 |
| tenders | 4 |
| transactions | 5 |
| Total | 115 |

These counts establish a post-install baseline; they are not independent proof of every record's integrity. No actual TRUNCATE was executed.

## Remaining work

Review other unnecessary grants and direct-write policies, especially tender state transitions and financial relationships. Review default privileges for future tables. Migration replay and production application remain unverified. The migration fails closed if an additional public table has client TRUNCATE privileges or disabled RLS. No production merge or payment release.
