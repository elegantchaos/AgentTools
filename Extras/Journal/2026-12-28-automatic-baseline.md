# Automatic Validation Baselines

A branch based on upstream main could pick up unrelated work in its validation scope when local main lagged behind. A local Git fixture reproduced this with a documentation change following a source edit already on the remote.

Committed validation refreshes the tracking ref before selecting the [baseline](../Documentation/Validation%20Design.md). A failed fetch warns and leaves cached history available. A diverged local main keeps its own history. The comparison uses commit IDs throughout and background workers receive the pinned result. Fast-forwarding an idle local checkout belongs to worktree setup.

## Review Fixes

The [review](../Reviews/PR43%20Review%202026-12-28.md) found that the fetch could hang. A slow SSH connection held validation up for as long as it lasted. One that asked for a passphrase never returned, because macOS suspends `ssh` when it reads the terminal from a background process group, and a suspended process does not act on `SIGTERM` until it resumes. The fetch now has 30 seconds. After that, its whole process group gets `SIGTERM` and then `SIGCONT`.

Fetching also gives a shallow clone an `origin/main` that shares no history with its commit. That counts as having no baseline. The fetch runs after the checkout has been accepted, so local edits are refused without waiting for the network.

## Design Wording, 31 December 2026

The design now defines the baseline under Terminology and gives the rules for choosing it under Request and scope, because both change-scoped and full validation use it. The rules are unchanged. This closes the last finding of the review. [Agents #77](https://github.com/elegantchaos/Agents/pull/77) updated the shared validation guidance to match 4.10.
