# Preparing Both Checkouts

Clean checkout preparation now resolves the pinned snapshot as well as live inputs, following [0010](../Decisions/0010-agt-owns-worktree-setup-and-dependency-preparation.md). A fixture with the paired index locked reused its pristine commit. An isolated Swift package built with full validation after preparation. No test evidence comes from preparation itself.

## Review Follow-Up

The [PR #38 review](../Reviews/PR38%20Review%202026-12-28.md) found that `agt prepare` failed after preparing the live checkout when a submodule commit was unpushed or a validation was running. Both now print what was skipped and finish successfully, as uncommitted changes already did. Permission and dependency failures are still errors, since finding those early is the point of preparing. Tests cover all three cases, and a paired checkout with a stray file in its submodule, which must not count as pristine.
