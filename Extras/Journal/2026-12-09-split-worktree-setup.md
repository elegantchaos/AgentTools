# Split Worktree Setup

Added `agt worktree path` and `agt worktree prepare` so runtimes can create the checkout through their own workflow. Preparation moves the checkout before initialising submodules and resolving dependencies. It reports the final absolute path for session attachment and names the retained checkout if setup fails. Standalone `agt worktree create` shares the preparation code.

Revised [decision 0010](../Decisions/0010-agt-owns-worktree-setup-and-dependency-preparation.md) to assign creation and attachment to the runtime, and final placement and preparation to AgentTools.

Targeted validation passed 332 tests. A built-CLI smoke test used a repository with a local submodule and paths containing spaces. It checked that lookup created no directories, relocation preceded submodule initialisation, the final path was printed, and preparation could be repeated there. Standalone creation passed the same submodule check.
