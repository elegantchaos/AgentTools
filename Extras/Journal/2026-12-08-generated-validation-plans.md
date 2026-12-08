# Generated Validation Plans

Added an opt-in `--generated-test-plan` experiment in separate AgentTools and Bookish worktrees. AgentTools generates an Xcode workspace and a plan under `.build/agt`, using local package members from the project's workspace. Targeted and change-scoped requests generate a narrow plan using the existing SwiftPM selection. Full validation generates a plan from the same package eligibility rules that choose standalone package tests. Packages outside the generated plan keep their standalone steps. The product builds still use the original workspace. The generated route checks Xcode's result bundle for the expected test bundles before reporting success. The experiment uses only validation-owned files, as described in [decision 0003](../Decisions/0003-validation-does-not-modify-the-project.md).

## Bookish Targeted Comparison

Bookish at `ee5c36d2` passed the Coding → Catalogue → Coding sequence on macOS with both backends. All three Xcode runs reported exactly the requested bundle, with 69, 162 and 69 passed tests respectively. SwiftPM reported the same counts, and the test function names matched for both packages. Both routes started with an empty build for Coding and used cached discovery for Catalogue. The warm SwiftPM figure is a repeat using the prototype binary with cached discovery.

| Target | SwiftPM | Generated Xcode plan |
| --- | ---: | ---: |
| Coding, first build | 38.03 s | 34.02 s |
| Catalogue, after Coding | 25.53 s | 16.52 s |
| Coding, warm | 4.77 s | 6.01 s |

The Xcode activity log contains a Swift compile action for `BookishInterchangeCodec.swift` on the first run and none on the Catalogue run. These timings are a single sequence, not a general performance estimate. The generated and original Bookish workspaces resolved the same two remote revisions for this experiment.

## Validation

`agt format` reported no lint findings. `agt validate --target AgentToolsCore` passed 330 tests. The prototype with `--generated-test-plan` also passed on the SwiftPM-only AgentTools repository. Bookish's pinned change-scoped probe commit `c129ddff` selected and passed the generated Coding plan.

Full validation passed on the same Bookish probe commit in 5m 14s, building the app for macOS and iOS and confirming all 15 expected bundles on each test platform. macOS reported 1,933 passes. The iOS simulator reported 1,914 passes and 5 skips. The generated inventory included BookishCatalogue and omitted tests from unchanged submodules. This run used a fresh product build directory and was a coverage check, without a paired full-run baseline.
