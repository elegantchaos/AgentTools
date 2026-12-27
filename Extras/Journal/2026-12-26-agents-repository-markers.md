# Agents Repository Markers

`agt refresh`, `agt rules` and `agt skills` now recognise the shared Agents checkout by `plugins/`, `runtimes/` and `COMMON.md`. The first marker was `skills/`.

## Why

Agents is moving its last three standalone skills, JavaScript, Python and Ruby, into plugins ([LP1](https://github.com/elegantchaos/Agents/blob/f79138a/extras/work/LP1%20Language%20Skills%20As%20Plugins.md)). They are the only contents of `skills/`, and Git does not keep an empty folder, so a fresh clone would have no `skills/` and every maintenance command would report that the repository is missing. `plugins/` holds what the commands install, so it is the better marker whether or not standalone skills exist. [Decision 0009](../Decisions/0009-agents-repository-defaults-to-the-shared-checkout.md) is revised to name it.

## What Was Checked

- The default-checkout tests failed with the old marker and pass with the new one.
- The error for a missing or incomplete checkout names all three markers. [The review of PR 35](../Reviews/PR35%20Review%202026-12-27.md) found that no test covered this, and one now does.
- With no `skills/` folder and no `.gitmodules`, `agt skills sync --all`, `link`, `status` and `audit --all` find no skills and succeed. This was tried on a clone named by `AGENTS_REPO_ROOT`.

## Left Alone

- `agt skills` stays, because Agents can still include an independently maintained skill as a submodule.
- `agt skills link` does not remove links to a skill that has gone. This migration's links are cleared by hand, once on each machine.
