# AgentTools Roadmap

Roadmap for Sam's curation. Last reconciled: **28 December 2026**.

This overview tracks current priorities, follow-up work and return points for `agt`. Shared guidance that uses `agt` is tracked in the [Agents roadmap](https://github.com/elegantchaos/Agents/blob/main/ROADMAP.md).

## You Are Here

**Current focus: road testing 4.9 and 4.10.** They bring more reliable validation, automatic baselines, recorded-pass reuse, build and run commands, paired worktree preparation, workflow linting, OpenCode skills, the Claude profile move, VM traces and simulator recordings.

Next, fix what road testing finds, then retire paired worktrees. Measure remaining storage costs before relocating builds.

## Current And Parked Work

| Slice | Finish condition | State |
| --- | --- | --- |
| Reuse recorded validation passes | Measure exact-commit opt-in reuse before considering reuse across parent commits. | See [0013](Extras/Decisions/0013-validation-reuses-recorded-passes.md). |
| Retire paired worktrees | A paired validation worktree is removed or pruned when its development worktree goes away. | Open question in the [Validation Design](Extras/Documentation/Validation%20Design.md). |
| Submodule test selection | Check the original Bookish case against the scheme-only exception. | A Git fixture covers committed upgrades and test-action changes. |
| Retire the separate `actionlint` step | A released AgentTools lints GitHub Actions workflows in `agt format`, and the [Git skill](https://github.com/elegantchaos/Agents/blob/main/plugins/baseline/skills/git/SKILL.md) no longer tells agents to run `actionlint` themselves. | Follow-up to PR #40, in [Agents #77](https://github.com/elegantchaos/Agents/pull/77). |
| Reuse in the validation skill | The `swift:validation` skill in Agents says when to use `agt validate --reuse`. | Follow-up to PR #37, in [Agents #77](https://github.com/elegantchaos/Agents/pull/77). |
| Baselines in the validation skill | The `swift:validation` skill in Agents says that committed validation fetches first, when it compares with `origin/main`, and what a failed fetch means. | Follow-up to PR #43, once 4.10 is released. |
| OpenCode in the shared guidance | The `baseline:refresh` skill, the README and each plugin's README in Agents cover OpenCode, including its skills folder. | Follow-up to OpenCode support in `agt refresh`, once 4.10 is released. |
| Remove links to retired submodule skills | `agt skills link` removes them, and `baseline:refresh` no longer has a manual step for it. | Candidate, from the PR #42 review. It needs a revision of [0001](Extras/Decisions/0001-runtime-skill-links.md). |
| VM builds through `agt build` | `agt vm start --build` builds the app that `agt build` would. It currently uses `agt validate --target`, which prefers a package target of the same name and can leave the app unbuilt. | Candidate, from the PR #34 review. |
| Build output off the internal drive | Per-project build output (`.build/agt` and the paired validation worktrees) can live on another volume, and `agt`'s data, state and cache folders can be overridden as 0012 allows. | Candidate, from PR #31. Measure what fills the drive first; per-project builds are the likely bulk. |

## Follow-Up: Reuse Across Parent Commits

Separate package tests could reuse results across parent commits if every transitive dependency, workspace resolution, scheme, platform and build input can be identified reliably. Measure the benefit before widening the key. Keep the default submodule policy and require recorded success even for revisions on a default branch.
