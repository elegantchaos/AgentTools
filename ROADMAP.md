# AgentTools Roadmap

Roadmap for Sam's curation. Last reconciled: **9 November 2026**.

This overview tracks current priorities, follow-up work and return points for `agt`. Shared guidance that uses `agt` is tracked in the [Agents roadmap](https://github.com/elegantchaos/Agents/blob/main/ROADMAP.md).

## You Are Here

**Current focus: adopt the 4.0.0 validation modes in shared guidance.**

PR #14 merged and is released as 4.0.0. Return point: merge elegantchaos/Agents#45 so the `swift:validation` skill uses the new flags, refresh the Swift plugin, and return to Bookish.

## Current And Parked Work

| Slice | Finish condition | State |
| --- | --- | --- |
| Paired-worktree validation | PR #14 merged and released; Agents #45 merged and the Swift plugin refreshed. | Merged and released as 4.0.0; Agents #45 pending. |
| Reuse recorded validation passes | Committed validation skips work whose inputs already passed, as described below, with a decision record. | Planned follow-up. |
| Retire paired worktrees | A paired validation worktree is removed or pruned when its development worktree goes away. | Open question in the [Validation Design](Extras/Documentation/Validation%20Design.md). |
| Sandbox setup for paired worktrees | `agt worktree create` and `agt prepare` create and prepare the paired worktree, so the first committed validation in a sandbox does not need Git metadata writes. | Candidate, from the PR #14 review. |
| Record iOS Simulator videos | Record a named scenario on an explicitly selected simulator, finalize a playable clip, and report its path. | Candidate. Start with a manual capture, then consider how recording could accompany the existing UI test lane. See [Hughes’s recording skill](https://github.com/kylehughes/agent-plugins-for-making-good-software/blob/ea711c19c39c4cdaee5943e5a7d3065cb2ae2426/plugins/apple-platform/skills/recording-ios-simulator-videos/SKILL.md). |
| Checks test device | Manual checks and UI tests run on a second test device per platform while validation uses the first, so neither waits for the other, as described below. | Candidate, from Bookish PR 159 on 26 November 2026. Not scheduled. |
| Build and run commands | An agent in a sandbox can build a product scheme and launch the result through `agt`, without stepping outside its sandbox, as described below. | Candidate, from Bookish S10 on 19 November 2026. |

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

## Candidate: Checks Test Device

`agt validate` creates the test devices it needs when they are missing, one per platform and OS version, named like `Test iPhone 27.2`. They are chosen to suit App Store screenshots, and UI tests and manual checks should run on them too, for consistency. Validation tests an app-hosted scheme on that device directly, without clones, and a simulator holds one installed app and data container per bundle identifier. A manual build or UI test run installed there while validation's iOS tests run can replace the test host, or be replaced by it, so agents wait for validation to finish before checking anything on the device. On 11 November a UI test run swapped builds with a manual check in exactly this way.

**Proposal.** Alongside each test device, `agt validate` also creates a twin from the same device type and runtime, named like `Test iPhone 27.2 (Checks)`. Validation keeps the plain device; UI tests, screenshots and manual checks use the twin. Both persist, so nothing is created or torn down per run, and the twin costs one extra boot.

**Alternatives.** Testing on clones, as parallel testing does, isolates every run but boots a clone each time and needs cleanup after a crash; worth measuring before ruling out. Using any other simulator on the same OS works today but loses device consistency.

**Open questions.** How agents and UI test runs find the twin, perhaps through an `agt` command that reports it; and whether two runs that both want the twin need a lock or an in-use check.

## Candidate: Build And Run Commands

An agent that needs to build an app and launch it, to check a change by hand or to hand it to Sam, has no `agt` command for it. A bare `xcodebuild build` inside an agent sandbox fails: Xcode evaluates each package manifest under its own `sandbox-exec`, and macOS refuses `sandbox_apply` inside an already sandboxed process, so package resolution fails for every package. The run also logs a stream of CoreSimulator errors, which are noise even for a macOS-only build. `agt validate` already turns these nested sandboxes off, so the agent ends up running `xcodebuild` outside its sandbox instead.

**Proposal.** `agt build` builds a product scheme for a platform and configuration, with the same nested-sandbox handling and DerivedData layout as validation, and prints the path of the built product. `agt run` builds, then launches the product with any launch arguments: a macOS app with `open`, and an iOS app on a booted simulator. Launch Services is blocked inside agent sandboxes, but `agt` already runs outside them through the sandbox exclusions `agt sandbox configure` sets, so `run` can launch the app too.

**Open questions.** Whether `build` should reuse validation's DerivedData, so a build after validation is incremental; and whether `run` overlaps with `agt vm launch` enough to share code.
