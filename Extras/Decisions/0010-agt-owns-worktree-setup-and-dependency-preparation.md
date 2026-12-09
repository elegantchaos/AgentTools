# 0010: AgentTools Owns Worktree Setup And Dependency Preparation

- Status: Accepted
- Date: 2026-10-29
- Revised: 2026-12-09

## Decision

The invoking runtime creates the development worktree using its supported method. AgentTools owns the destination convention and prepares the checkout at that destination. It moves a checkout created elsewhere before initialising submodules, and prepares dependencies where validation expects them. Dependency preparation is also available for an existing checkout. AgentTools offers standalone creation for callers that can choose the destination when creating the checkout.

AgentTools also creates and maintains a persistent validation worktree for each development worktree that requests change-scoped or full validation. Only requests from the paired development worktree reuse it. AgentTools owns checkout updates and dependency preparation in that managed worktree. The [Validation Design](../Documentation/Validation%20Design.md) describes the ownership and execution rules.

Preparation is separate from building and testing. Successful preparation is not validation evidence.

AgentTools commands remain within the caller's permissions and do not escalate themselves. Authorization for broader execution and runtime-specific checkout attachment or working-context changes belong to the invoking runtime and its guidance.

## Context

Runtimes can impose a creation location. Keeping final placement and preparation together lets the runtime create the checkout while preserving a predictable project-local path. Fresh checkouts can require Git metadata writes to materialise dependencies before sandboxed test runs.
