# Help Centre and public tender API — acceptance checkpoint

Date: 30 November 2026
Scope: draft PR #14, preview at commit `94387ff5e72f6d1f8a9a89f55ad1de0ea1198751`. The owner performed manual browser tests; screenshots and confirmations were supplied in the development conversation. These are not independently executed integration tests.

| Check | Result / evidence |
| --- | --- |
| Preview and homepage | Owner screenshots showed accessible preview and public tender cards |
| Help Centre and navigation | Owner screenshots showed role guides, FAQ and API example |
| Guided live tender lookup | Owner screenshot showed IT Equipment Supply (Gauteng) |
| Public GET endpoint | Owner screenshot showed JSON with one published tender and selected public fields |
| Draft status rejection | Owner confirmed expected error while signed out |
| Invalid negative limit | Owner confirmed expected validation error |
| Matching and nonmatching title search | Owner screenshots showed one matching record and empty results respectively |
| Guided questions and off-topic fallback | Owner confirmed accurate replies and redirection to platform guidance |
| Draft status rejection by role | Owner confirmed expected rejection as sponsor, bidder and administrator |
| Mobile responsiveness | Owner confirmed homepage, navigation, chat controls, Help Centre and no unintended horizontal page scrolling |

## Limits and remaining review

- The invalid-status checks exercise request validation before the database query. They do not establish RLS isolation or prove that successful requests return the same allowed public fields across all authenticated roles. Repeat valid public-status and unfiltered requests as each role before merge.
- HTTP status codes were not independently captured. No full accessibility, rate-limit, concurrency, or database integration testing was performed here.
- UI findings: link contrast, chat suggestion layout, inconsistent branding and raw enum labels. UI-only refinements require fresh CI and browser regression checks. API values and procurement mutations remain unchanged.
- Keep the PR in draft. The stacked base PRs, database authorization and document-scanning privacy remain release considerations. Payment-release testing is paused; no payment was released in this checkpoint.
