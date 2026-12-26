# Validation Reliability

[Bookish follow-ups](2026-12-09-bookish-validation-defect-follow-ups.md) supplied two cases. In a temporary Swift package, move a copied Seeds directory and its Bundle.module accessor from target One to Two. Run `agt validate --full --platforms macOS,iOS` before and after the move in the same checkout. With 4.8.0 the old bundle remained in device, simulator and SwiftPM product directories. A clean run of the same commit left only the current bundle. Tests passed in both cases. The candidate removed the old bundle on switches in both directions. The original multi-package Bookish failures remain unverified.

Under the [checkout ownership rule](../Decisions/0003-validation-does-not-modify-the-project.md), compare the previous paired HEAD with the requested commit before reset. Discard paired build directories on potential resource removal. This can rebuild more than necessary. A source edit keeps incremental state.

A Git fixture with a published submodule reproduced extra selection for a committed scheme upgrade stamp. The exception applies only to separate full-validation tests under the changed policy. A changed test action still selects the package. [Product scheme coverage](../Decisions/0008-full-validation-runs-package-tests-through-the-product-scheme.md) stays intact.

On PR #30 the local main at 8ae2bbe selected 91 files for a three-file documentation change. The plan now reports the pinned baseline and the alternative when a stale local main affects selection. [Agents #45](https://github.com/elegantchaos/Agents/pull/45) merged on 9 November.
