# Opt-In Validation Evidence

[0013](../Decisions/0013-validation-reuses-recorded-passes.md) and [0008](../Decisions/0008-full-validation-runs-package-tests-through-the-product-scheme.md) require recorded evidence. Use an exact parent revision because workspace and local dependencies can affect a submodule step. A second foreground run and a background run reused both steps of a temporary package with the original dates. A changed environment and an explicit fresh request ran the steps again. Including per-invocation process identities originally prevented reuse.

Sam confirmed both decision records as written on 28 December 2026.

## Review Follow-Up

The [PR #37 review](../Reviews/PR37%20Review%202026-12-28.md) found that two identical commands from a sandboxed agent never matched. Fourteen variables differed between them, all proxy settings with a new port or credential each time. Those and session variables no longer count. Other variables still do, since a manifest can read any of them. A saved pass now holds a digest for each kind of input and each variable, so a run that cannot reuse it says what changed.

An ordinary passing run used to delete the saved pass. Every committed run now records what passes, and `--reuse` only decides whether saved passes are read. Simulators start only for test steps that will run.
