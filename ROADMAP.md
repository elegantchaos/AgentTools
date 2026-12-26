# AgentTools Roadmap

Roadmap for Sam's curation. Last reconciled: **26 December 2026**.

This overview tracks current priorities, follow-up work and return points for `agt`. Shared guidance that uses `agt` is tracked in the [Agents roadmap](https://github.com/elegantchaos/Agents/blob/main/ROADMAP.md).

## You Are Here

**Current focus: validation reliability before recorded-pass reuse.**

Next, add build and run commands, prepare and retire paired worktrees, improve example diagnostics and integrate workflow linting. Measure remaining storage costs before relocating builds. Follow up with the Claude profile move, VM traces and simulator recordings.

## Current And Parked Work

| Slice | Finish condition | State |
| --- | --- | --- |
| Validation baseline | Show the pinned comparison and flag a stale local main when it changes scope. | Diagnostic implemented. Automatic selection remains open. |
| Reuse recorded validation passes | Committed validation skips work whose inputs already passed, as described below, with a decision record. | Planned follow-up. |
| Retire paired worktrees | A paired validation worktree is removed or pruned when its development worktree goes away. | Open question in the [Validation Design](Extras/Documentation/Validation%20Design.md). |
| Submodule test selection | Check the original Bookish case against the scheme-only exception. | A Git fixture covers committed upgrades and test-action changes. |
| Developer example apps in validation | A package can opt into validation of a tracked example workspace in the same snapshot, and standalone labs get a clear diagnostic when a local dependency is absent from that snapshot. | Candidate. [Example App Validation](Extras/Journal/2026-12-14-example-app-validation.md) records the distinct cases and acceptance checks. |
| Resource moves | Verify the original Bookish transition. | A smaller macOS and iOS fixture reproduced stale bundles. Paired builds now invalidate on possible resource removal. |
| Retire the separate `actionlint` step | A released AgentTools lints GitHub Actions workflows in `agt format`, and the [Git skill](https://github.com/elegantchaos/Agents/blob/main/plugins/baseline/skills/git/SKILL.md) no longer tells agents to run `actionlint` themselves. | Follow-up to PR #40, once it is released. |
| Sandbox setup for paired worktrees | `agt worktree create` and `agt prepare` create and prepare the paired worktree, so the first committed validation in a sandbox does not need Git metadata writes. | Candidate, from the PR #14 review. |
| Build and run commands | An agent in a sandbox can build a product scheme and launch the result through `agt`, without stepping outside its sandbox, as described below. | Candidate, from Bookish S10 on 19 November 2026. |
| Build output off the internal drive | Per-project build output (`.build/agt` and the paired validation worktrees) can live on another volume, and `agt`'s data, state and cache folders can be overridden as 0012 allows. | Candidate, from PR #31. Measure what fills the drive first; per-project builds are the likely bulk. |

## Follow-Up: Reuse Recorded Validation Passes

Committed validation re-runs work that has already passed for identical inputs. A branch that keeps an `integration/<app>` submodule branch tests that submodule on every full run until the branch merges, and re-validating a commit that already passed repeats the whole run.

**Proposal.** Record each passing step with a key covering everything that can affect its result, and skip a step whose key already has a recorded pass:

| Step | Key |
| --- | --- |
| Whole run | Superproject commit, scope, effective configuration and toolchain. |
| Submodule package tests | Submodule commit, the commits of its local path dependencies, toolchain and platform. |

A submodule package's own tests are then skipped when its commit has a recorded pass or is already on the submodule's default branch, and otherwise run once and are recorded. Branch names are not used: an integration branch holds work that has not been through the submodule's own validation.

**Rules.**

- Record only passes, per step, so a failure elsewhere keeps a good step's result. Failures always rerun.
- Report a reused step as reused, with the commit and date it ran at, never as a fresh pass.
- `--no-reuse` forces a rerun for flaky or environment-dependent tests.
- Targeted validation never reuses results, because it checks live edits.
- Keep records per paired worktree, alongside the background status, and preserve them through `--clean`.
- `testSubmodules` gains `untested`, the new default; `changed` is removed.

**Deferred.** Reuse for local packages inside the repository, keyed by the tree hash of the package directory and its local dependencies. Workspace members resolve through the workspace's `Package.resolved`, and resources or scheme settings can sit outside the package directory, so a missed input would reuse a result that no longer applies. Consider it only if the first two keys do not save enough time.

**Records.** A new decision ("Validation reuses recorded passes for identical inputs"), a revision of decision 0008 so recorded evidence decides submodule testing, and updates to the Validation Design and the `swift:validation` skill.

## Candidate: Build And Run Commands

An agent that needs to build an app and launch it, to check a change by hand or to hand it to Sam, has no `agt` command for it. A bare `xcodebuild build` inside an agent sandbox fails: Xcode evaluates each package manifest under its own `sandbox-exec`, and macOS refuses `sandbox_apply` inside an already sandboxed process, so package resolution fails for every package. The run also logs a stream of CoreSimulator errors, which are noise even for a macOS-only build. `agt validate` already turns these nested sandboxes off, so the agent ends up running `xcodebuild` outside its sandbox instead.

**Proposal.** `agt build` builds a product scheme for a platform and configuration, with the same nested-sandbox handling and DerivedData layout as validation, and prints the path of the built product. `agt run` builds, then launches the product with any launch arguments: a macOS app with `open`, and an iOS app on a booted simulator. Launch Services is blocked inside agent sandboxes, but `agt` already runs outside them through the sandbox exclusions `agt sandbox configure` sets, so `run` can launch the app too.

**Open questions.** Whether `build` should reuse validation's DerivedData, so a build after validation is incremental; and whether `run` overlaps with `agt vm launch` enough to share code.
