# Milestone trigger search-path correction

## Owner-reported demo verification

The rollback-only evidence submission regression initially failed with SQLSTATE 42P01 in validate_milestone_amounts(), which used unqualified table names and inherited the hardened caller's empty search_path.

The owner tested and installed the schema-qualified replacement with an explicit empty search_path and retained SECURITY INVOKER. Original checksum: `d58ce601bb886eee167bfbf5206406d7`. Tested and installed checksum: `3bfcc6105f95995c5b5781202579be98`.

Rollback-only tests under an empty search_path confirmed that a valid milestone update succeeded and an excessive allocation was rejected, with the R400,000 test milestone amount unchanged. Permanent verification confirmed one enabled milestone trigger, six milestones, five transactions and 46 audit events.

## Limitations

This preserves existing allocation logic, not a full allocation security or concurrency solution. Positive amount enforcement, awarded-bid relationship checks, RLS visibility, consistent transaction locking and authenticated role regression remain outstanding. The submission regression must be rerun; it has not yet passed. Migration replay is unverified; this repository version accepts the original or installed checksum for repeat application. No payment release or production merge.
