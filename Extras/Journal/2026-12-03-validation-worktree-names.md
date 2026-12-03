# Validation Worktree Names

Paired validation worktrees previously all used the directory name `checkout`. AgentTools now creates `root (validation)` for the primary checkout and `name (validation)` for a linked checkout. Keeping the linked checkout's directory name first makes the pair easy to recognise in Git clients and stable across branch switches. The new directory has its own ownership marker alongside it. Existing `checkout` directories remain in place, and the first run at the new path builds a fresh cache.

The naming change follows [0003 · Validation does not modify the project](../Decisions/0003-validation-does-not-modify-the-project.md). The background validation tests exercise the root and linked names through real Git worktrees.
