# OpenCode Skills

`agt refresh` now gives OpenCode the shared plugins' skills. It links each one into OpenCode's own skills folder as `plugin:skill`, such as `swift:language`.

## Why Links

OpenCode cannot install the Claude Code or Codex plugins. Its configuration does take a list of skill folders, and listing the five plugins there was the first idea. It does not work: OpenCode 2.6.7 identifies a skill by the name of its folder and keeps one skill for each name. Swift, JavaScript, Python and Ruby each have a `language` skill, so three of them disappear.

Both ways were tried on OpenCode 2.6.7 with throwaway configuration folders:

| Approach | Our skills loaded |
| --- | --- |
| Five folders listed in `opencode.jsonc` | 14, with only Ruby's `language` |
| Links named `plugin:skill` | All 17 |

The full name is also the one the shared guidance uses, so an instruction to use `swift:testing` finds it. Links leave the user's configuration files alone.

`~/.agents/skills` was not an option. OpenCode and Codex both read it, so links there would reach Codex as well as its plugins. Old links in that shared folder went unnoticed for months. [Agents #76](https://github.com/elegantchaos/Agents/pull/76) describes them; it was closed unmerged once the folder itself had been removed.

## Retired Skills

`agt skills link` never removes a link to a skill that has gone. The plugin links are different: every refresh removes those that the marketplace no longer accounts for. A link is only removed when its name has the `plugin:skill` form and it points into the repository's `plugins/` folder, or at the skill of that name in another checkout. The second case matters after a refresh from a branch, whose links would otherwise stay behind. If a listed plugin's folder is missing, the refresh stops before it removes anything.

This stays within [decision 0001](../Decisions/0001-runtime-skill-links.md): `agt` replaces and removes only links, never real files or folders.

## Also Changed

- `agt skills link` includes OpenCode's skills folder, and no longer creates empty skills folders when there is nothing to link.
- `agt skills status` has a column for OpenCode.
- An empty `CODEX_HOME`, `CLAUDE_CONFIG_DIR` or `OPENCODE_CONFIG_DIR` counts as unset. Before, it meant the working directory.
- One type now reads the marketplace files, and `agt refresh` chooses in one place between running a runtime's commands and linking.

## What Was Checked

The built `agt refresh` ran twice against a throwaway home. OpenCode then reported all 17 skills by their full names. The second run changed nothing except to remove a retired link planted between the two.

The [review of PR #42](../Reviews/PR42%20Review%202026-12-28.md) found that no automated test covered the step that joins refresh to OpenCode. There is one now, and it fails when that step is taken out.

OpenCode has no sandbox. Its `permissions` rules can restrict files outside the project, but they allow them by default, so `agt sandbox configure` has nothing to add and is unchanged.
