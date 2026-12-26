# Validation Reliability

[Bookish follow-ups](2026-12-09-bookish-validation-defect-follow-ups.md) supplied two cases. In a temporary Swift package, move a copied Seeds directory and its Bundle.module accessor from target One to Two. Run `agt validate --full --platforms macOS,iOS` before and after the move in the same checkout. With 4.8.0 the old bundle remained in device, simulator and SwiftPM product directories. A clean run of the same commit left only the current bundle. Tests passed in both cases. The candidate removed the old bundle on switches in both directions. The original multi-package Bookish failures remain unverified.

Under the [checkout ownership rule](../Decisions/0003-validation-does-not-modify-the-project.md), compare the previous paired HEAD with the requested commit before reset. Discard paired build directories on potential resource removal. This can rebuild more than necessary. A source edit keeps incremental state.

A Git fixture with a published submodule reproduced extra selection for a committed scheme upgrade stamp. The exception applies only to separate full-validation tests under the changed policy. A changed test action still selects the package. [Product scheme coverage](../Decisions/0008-full-validation-runs-package-tests-through-the-product-scheme.md) stays intact.

On PR #30 the local main at 8ae2bbe selected 91 files for a three-file documentation change. The plan now reports the pinned baseline and the alternative when a stale local main affects selection. [Agents #45](https://github.com/elegantchaos/Agents/pull/45) merged on 9 November.

## Developer Examples

Checked the [example cases](2026-12-14-example-app-validation.md) in an isolated copy of NavigationFlexiView at d1e38a2. The default plan included only the library. Explicit workspace selection built Example for macOS and iOS in both Extras/Example and Developer/Demo. After pointing the project at an ignored package copy, full validation named the project and missing dependency before scheme discovery. Targeted macOS validation built the live example. Tests cover both the JSON project.xcproj and project.pbxproj formats.

## Bookish Replay

A subsequent run in a disposable Bookish clone reproduced the failure. Run `agt validate --full --platforms iOS --test-platforms iOS` on 5ebbac80, then ee307f1f, then 5ebbac80 again. The middle revision moves resources from BookishApp to BookishCatalogue. Version 4.8.0 passed the first two runs. On the reverse switch the build passed and the test log listed 166 failure entries including repeats. Both bundles survived in Products and IndexSectionSeed.bookish.json was absent from BookishAppTests.xctest. A clean run passed on the same simulator.

The candidate at 96f0010 passed both switches without explicit cleaning. On the reverse switch the seed was back in the BookishApp bundle in the app and test product, matching the clean layout.
