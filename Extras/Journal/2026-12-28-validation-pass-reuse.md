# Opt-In Validation Evidence

[0013](../Decisions/0013-validation-reuses-recorded-passes.md) and [0008](../Decisions/0008-full-validation-runs-package-tests-through-the-product-scheme.md) require recorded evidence. Use an exact parent revision because workspace and local dependencies can affect a submodule step. A second foreground run and a background run reused both steps of a temporary package with the original dates. A changed environment and an explicit fresh request ran the steps again. Including per-invocation process identities originally prevented reuse.
