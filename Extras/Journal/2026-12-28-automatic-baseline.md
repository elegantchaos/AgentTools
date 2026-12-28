# Automatic Validation Baselines

A branch based on upstream main could pick up unrelated work in its validation scope when local main lagged behind. A local Git fixture reproduced this with a documentation change following a source edit already on the remote.

Committed validation refreshes the tracking ref before selecting the [baseline](../Documentation/Validation%20Design.md). A failed fetch warns and leaves cached history available. A diverged local main keeps its own history. The comparison uses commit IDs throughout and background workers receive the pinned result. Fast-forwarding an idle local checkout belongs to worktree setup.
