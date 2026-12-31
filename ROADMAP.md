# AgentTools Roadmap

Roadmap for Sam's curation. Last reconciled: **31 December 2026**.

This overview tracks current priorities, follow-up work and return points for `agt`. Shared guidance that uses `agt` is tracked in the [Agents roadmap](https://github.com/elegantchaos/Agents/blob/main/ROADMAP.md).

## You Are Here

**Current focus: road testing 4.9 and 4.10.** They bring more reliable validation, automatic baselines, recorded-pass reuse, build and run commands, paired worktree preparation, workflow linting, OpenCode skills, the Claude profile move, VM traces and simulator recordings.

Merged since 4.10.1 and waiting for a release: `agt format` fails on any lint finding, `agt validate` fails on warnings in our own code, and AgentTools' own targets follow the shared Swift settings, so installing `agt` will need Swift 6.4.

Next, fix what road testing finds, then retire paired worktrees. Measure remaining storage costs before relocating builds.

## Current And Parked Work

| Slice | Finish condition | State |
| --- | --- | --- |
| Reuse recorded validation passes | Measure exact-commit opt-in reuse before considering reuse across parent commits. | Opt-in reuse is in 4.9 and has not been measured. See [0013](Extras/Decisions/0013-validation-reuses-recorded-passes.md). |
| Retire paired worktrees | A paired validation worktree is removed or pruned when its development worktree goes away. | Open question in the [Validation Design](Extras/Documentation/Validation%20Design.md). |
| Submodule test selection | Check the original Bookish case against the scheme-only exception. | The exception is in 4.9. A Git fixture covers committed upgrades and test-action changes; the Bookish case has not been checked. |
| OpenCode in the shared guidance | The `baseline:refresh` skill, the README and each plugin's README in Agents cover OpenCode, including its skills folder. | Not started. `agt refresh` has supported OpenCode since 4.10. |
| Strict findings in the shared guidance | The `swift:validation` and `swift:language` skills in Agents say that `agt format` fails on lint findings and `agt validate` fails on warnings in our own code. | Waits for the release that includes [the strict findings work](Extras/Journal/2026-12-30-strict-findings.md). |
| Remove links to retired submodule skills | `agt skills link` removes them, and `baseline:refresh` no longer has a manual step for it. | Candidate, from the PR #42 review. It needs a revision of [0001](Extras/Decisions/0001-runtime-skill-links.md). |
| VM builds through `agt build` | `agt vm start --build` builds the app that `agt build` would. It currently uses `agt validate --target`, which prefers a package target of the same name and can leave the app unbuilt. | Candidate, from the PR #34 review. |
| Helper scripts through `agt script` | Draft decision [0005](Extras/Decisions/0005-agt-manages-agent-scripts.md) is accepted or dropped. | Draft since 25 September. Nothing is built. |
| Build output off the internal drive | Per-project build output (`.build/agt` and the paired validation worktrees) can live on another volume, and `agt`'s data, state and cache folders can be overridden as 0012 allows. | Candidate, from PR #31. Measure what fills the drive first; per-project builds are the likely bulk. |

## Follow-Up: Reuse Across Parent Commits

Separate package tests could reuse results across parent commits if every transitive dependency, workspace resolution, scheme, platform and build input can be identified reliably. Measure the benefit before widening the key. Keep the default submodule policy and require recorded success even for revisions on a default branch.
