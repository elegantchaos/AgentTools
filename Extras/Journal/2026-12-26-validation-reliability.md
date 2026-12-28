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

## Review Follow-Up

The [PR #33 review](../Reviews/PR33%20Review%202026-12-28.md) found that clearing products also threw away resolved dependencies, and that a resource moved inside a submodule cleared nothing.

- `ValidationPaths.discardProducts()` now owns the clearing. It keeps Xcode's `SourcePackages` and SwiftPM's checkouts, repositories, artifacts, registry and `workspace-state.json`, and removes everything else, so an unfamiliar kind of build output cannot survive.
- A moved submodule is compared commit by commit in the development checkout, following nested submodules. Clearing on every submodule move would be simpler, but projects that move submodules often would lose incremental builds. A commit that is not available locally counts as a possible removal.
- Change-scoped validation that builds a product scheme gives the same message about unavailable local packages as full validation.
- Tests now cover deletions that must keep warm products as well as those that must clear them.

A small package with one remote dependency was validated in full for macOS and iOS while its resource folder moved from one target to another and back. Each run left only the current bundle, and the dependency checkouts kept their original creation times. The Bookish replay above was not repeated with this version.
