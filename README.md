# AgentTools

[![Tests](https://github.com/elegantchaos/AgentTools/actions/workflows/Tests.yml/badge.svg)](https://github.com/elegantchaos/AgentTools/actions/workflows/Tests.yml)
[![Latest release](https://img.shields.io/github/v/release/elegantchaos/AgentTools)](https://github.com/elegantchaos/AgentTools/releases)
[![Swift 6.2](https://img.shields.io/badge/swift-6.2-F05138.svg)](https://swift.org)
![Platform: macOS](https://img.shields.io/badge/platform-macOS-lightgrey.svg)

Command-line tools for agent-driven development: maintenance for the shared [Agents](https://github.com/elegantchaos/Agents) repository, and standard formatting and validation for Swift repositories.

## Installation

Install the latest release with [Mint](https://github.com/yonaskolb/Mint):

```shell
mint install elegantchaos/AgentTools
```

## Usage

```shell
agt <command>
```

Show the installed version with `agt --version`.

`agt refresh`, `agt rules` and `agt skills` use `~/.local/share/agents` by default and can run from any directory. Set `AGENTS_REPO_ROOT` to use a different checkout. The default checkout must contain `plugins/`, `runtimes/` and `COMMON.md`. Run `agt format`, `agt prepare` and `agt validate` from anywhere inside the Swift repository being checked; they act on the root of its git working tree. `agt sandbox configure`, `agt calendar` and `agt ui` run anywhere. `agt links` runs anywhere inside a Git checkout. `agt vm` reads its settings from the repository holding the directory it runs in, when there is one, and otherwise from your own configuration. Your own configuration is `~/.config/agt/config.json`, or `$XDG_CONFIG_HOME/agt/config.json` when that variable is set to an absolute path.

### Local Claude Code

From a terminal, launch Claude Code against an Ollama server already running at `http://127.0.0.1:11434`:

```shell
agt claude
agt claude --model qwen3.6:35b-a3b-q4_K_M
```

The launcher reads the installed models at startup and shows them by their Ollama IDs in `/model`. It starts with the saved model when installed and falls back to `gpt-oss:20b`. Use `--model` to choose a model for one launch.

Sessions use a short system prompt and have no tools. The launcher runs in your current directory and keeps its own Claude profile under `$XDG_DATA_HOME/agt/ClaudeOllama`, defaulting to `~/.local/share/agt/ClaudeOllama`. Existing profiles in `~/Library/Application Support/AgentTools/ClaudeOllama` stay in place. Expect to complete onboarding once at the new location. Onboarding, workspace trust, and session history persist there. Claude reads model preferences, effort, and any thinking or token limits you set from `.claude/settings.json` in that profile. For your hosted models and regular configuration, run `claude`.

### Refresh

Bring this machine's Claude Code, Codex and OpenCode up to date with the Agents repository:

```shell
agt refresh
```

It runs `agt skills sync --all`, `agt skills link` and `agt sandbox configure`, then installs or refreshes every plugin in the repository's marketplace files (`.claude-plugin/marketplace.json` for Claude Code and `.agents/plugins/marketplace.json` for Codex). OpenCode cannot install the plugins, so each of their skills is linked into `~/.config/opencode/skills` under its full name, such as `swift:language`. Links to skills that the plugins no longer provide are removed, including any made from another checkout of the repository; your own skills and links there are left alone. Each runtime's command is found on `PATH`, or else in its usual install locations, including the copies bundled with the Claude and ChatGPT apps; a runtime that is not installed is skipped. Plugin commands are printed before launch and run with `/dev/null` as input. They share `agt`'s process group so terminal output and cleanup can complete and Ctrl-C reaches the children. Every step is safe to repeat. It does not update `agt` itself; `mint install elegantchaos/AgentTools` does.

### Rules

Inspect differences between canonical shared rules and Codex runtime copies:

```shell
agt rules status
```

Synchronize canonical rules into the runtime rules directory:

```shell
agt rules sync
```

### Skills

Initialize or update all public skill submodules to their recorded revisions:

```shell
agt skills sync --all
```

Rebuild runtime skill links in `~/.codex/skills`, `~/.claude/skills` and `~/.config/opencode/skills` (or under `CODEX_HOME`, `CLAUDE_CONFIG_DIR` and `OPENCODE_CONFIG_DIR` when set). OpenCode's folder follows `XDG_CONFIG_HOME` too. Existing links are replaced; any other file or directory with a skill's name is left in place and reported as an error:

```shell
agt skills link
```

Inspect submodule and runtime-link status:

```shell
agt skills status
```

Audit skills for publication blockers:

```shell
agt skills audit --all
```

### Calendar

List today's events, or those for up to 14 days from today:

```shell
agt calendar events
agt calendar events --days 7
```

List incomplete reminders due within the same range, or overdue by up to seven days:

```shell
agt calendar reminders --days 3
```

Each item is one line: its date and time, its title, an event's location, and the calendar or list it is in. Multi-day all-day events show their final included date, so an ongoing event's span is visible. Text is reduced to a single line of at most 80 characters, because calendar text can come from anyone who sends an invitation. Notes, attendees, URLs and attachments are never read.

macOS grants calendar and reminder access to the process responsible for the program asking, normally the terminal or app that started it. So that the permission belongs to `agt` alone, `agt calendar` runs a second `agt` as its own responsible process, using a private macOS function, and that process reads the calendar. Whenever `agt` is its own responsible process it accepts only `agt calendar` and the `agt ui` commands that need permissions, so nothing else it could run, and nothing those would start, inherits the permission.

`events` and `reminders` request full access to their own resource when macOS reports that permission is undetermined, then continue the query if approved. Existing grants need no request. The permission is tied to the exact `agt` binary, so the first query after an update may prompt again. Denied or write-only access points to System Settings; restricted access reports the system policy.

Use `--no-prompt` on either query to suppress permission requests, for example `agt calendar events --no-prompt`. The query still reads with an existing grant, but fails without reading anything when access is missing. Use it for anything unattended, such as a scheduled or background agent, where nobody can answer a permission dialog. Without it, a query waits two minutes for an answer, then fails without reading anything. macOS leaves its dialog open after that, and answering it later still takes effect. There is no separate `authorize` command.

An agent sandbox can make EventKit report permission as undetermined even when access has already been granted. Run queries outside the sandbox through the agent's approval flow. If a sandboxed query fails, retry it outside; a failed request alone does not establish that permission was denied. Permission-request failures name the resource and preserve the macOS error domain and code. These commands do not change sandbox settings or escalate themselves.

To include only some calendars or reminder lists, name them in your `~/.config/agt/config.json`:

```json
{
  "calendar": {
    "calendars": ["Home", "Work"],
    "reminderLists": ["Reminders"]
  }
}
```

This filters out calendars you do not want reported, such as subscriptions. It is not a security boundary, since anything running as you can edit the file.

### UI

Drive a macOS login session from the command line: capture the screen, post mouse and keyboard input, and read or press elements through the accessibility tree. It is meant for a disposable test machine or VM driven over ssh, never for the Mac you are using, because it moves the real pointer and types into whatever is frontmost. A user must be logged in to the console, and ssh must log in as that user.

```shell
agt ui launch ./Bookish.app -- -someLaunchArgument
agt ui tree --app com.elegantchaos.Bookish --depth 8
agt ui press "Add Book" --role AXButton
agt ui press link-entry.authors
agt ui click 530 598 --count 2 --modifiers shift
agt ui drag 300 598 600 598
agt ui scroll 530 598 --down 200
agt ui type "Dune"
agt ui key cmd+n
agt ui screenshot ~/shot.png --app com.elegantchaos.Bookish
agt ui quit com.elegantchaos.Bookish
```

`tree` prints JSON: each element's role, subrole, title, value, identifier, description, enabled state and frame, where it has them, then its children. Elements cut off by `--depth`, and the menu bar unless `--menus` is given, report `omittedChildren` instead. `press` searches breadth first, menus included, for an exact title, identifier or description, optionally narrowed by `--role`, and performs the element's press action without moving the pointer. An element with no press action that can take keyboard focus, such as a text or search field, is focused instead, and its application brought to the front, so that a following `type` goes to it. If the field refuses focus, `press` clicks the centre of its visible part, and fails with the field's frame when it is scrolled out of view. `--app` takes a bundle identifier or process identifier and defaults to the frontmost application.

Coordinates are screen points from the top left of the main display. Element frames use the same coordinates, and a display screenshot has one pixel per point, so either gives a point to click directly. A window screenshot reports its origin, to add to its pixel positions. `key` names keys on a US keyboard, joined with modifiers by `+`: `cmd`, `shift`, `option`, `control` and `fn`, then a letter, digit, punctuation mark or a name such as `return`, `escape`, `tab`, `space`, `delete`, `left` or `f1`. `type` sends each character as itself, whatever the layout, and presses Return for newlines. The receiving app still applies its own autocorrection and capitalisation. Every event carries exactly the modifiers its command asks for.

Like `agt calendar`, the commands that need a permission run a second `agt` as its own responsible process, so macOS asks for the permission for `agt` itself, not for the terminal or ssh session that started it. Granting `agt` therefore gives nothing to other commands run over ssh. In System Settings > Privacy & Security, add the `agt` executable under Device Control and Data Access (called Accessibility before macOS 27) for `tree`, `press` and input events, and under Screen & System Audio Recording for `screenshot`. A command that lacks a permission fails before doing anything and names the executable to allow. The grant is tied to that build's code signature, so a rebuilt `agt` needs granting again, while copying the same build over itself keeps it. `launch` and `quit` need no permission. `quit` waits up to ten seconds for the application to exit; a save sheet or other dialog keeps it open, and `--force` kills it.

### Record a simulator

Run `agt record "Open Shelf" --simulator <UDID> --seconds 15` in a repository. Pick a booted device with `xcrun simctl list devices booted`. Everything displayed on that simulator can appear in the clip. The default is ten seconds, measured from the first frame. The command asks simctl to finalise the movie, checks playback and prints a unique path under `.build/recordings/`. It leaves the simulator running. Stopping the command early stops the recording and discards the clip.

### VM

Run a macOS app in a throwaway [tart](https://tart.run) clone and drive it from the host with `agt ui`, without touching the Mac you are using. The clone is made from a base image that auto-logs in a test user, has Remote Login on, and has an `agt` granted Device Control and Data Access and Screen Recording, as described under UI. Clones copy the base image's disk, so they inherit those grants.

```shell
agt vm start --build
agt vm launch --env TEST_MUTATION_STORE=local Leaves.app -- -FeatureMode development
agt vm ui tree --app com.elegantchaos.Bookish --depth 8
agt vm trace --attach Bookish --template "Time Profiler" --seconds 10 bookish.trace
agt vm ui press "Add Book" --role AXButton
agt vm ui screenshot shot.png --app com.elegantchaos.Bookish
agt vm check
agt vm stop
```

`start` refuses while the base image is running, since a copy of a running image's disk can be caught mid-write. Otherwise it clones the base image, boots the clone headless, or with a window to watch when given `--window`, and shares a host folder with it read-only. It returns once the guest user owns the console and Finder is running, printing the clone's name and address. The share defaults to validation's Debug build products, where targeted validation and `--build` put them; `--share` names another folder. `--build` first builds the scheme for macOS, as `agt validate --target <scheme>` does. If the clone does not become ready, it is deleted, and the error names tart's log, which is kept in `~/.local/state/agt/vm`, or under `$XDG_STATE_HOME` when that is set. Once the clone is ready, `start` compares its macOS version and the version of its `/Applications/Xcode.app` with this Mac's macOS and the Xcode that `xcode-select` selects, and prints a warning naming both versions when the clone's is older or its Xcode is missing. A clone is a copy of the base image, so the warning means the base image needs updating; it never stops the clone starting.

`launch` opens an app as the guest user, from a path relative to the share or an absolute guest path. Repeat `--env NAME=VALUE` to set environment variables, and put app arguments after `--`. The variables apply to the clone's whole desktop session, so an app reopened there, from Finder or the Dock, keeps them; arguments apply to that launch only. Each launch replaces the variables the last one set before it opens the app, so they stay changed even if the app fails to open. Logging out or restarting the clone clears them. Names are case-sensitive shell identifiers; `AGT_VM_ENVIRONMENT` is reserved, because `agt` keeps the names it set there. Values are literal strings and may be empty or contain equals signs. The last `--env` for a name wins. Quit any running instance before changing its launch environment. `ui` passes everything after its own options to the guest's `agt ui` and exits with its status. A screenshot's path is a host path: the guest writes a temporary file, which is copied back and deleted. `trace` records a process that is already running in the clone with Instruments, ten seconds of Time Profiler unless `--seconds` and `--template` say otherwise, and copies the trace to a new `.trace` path on the host; it refuses a path that already exists. The clone needs Xcode, because the recording uses its `xctrace`. `check` makes the same version comparison in a running clone, naming the clone, since it may come from an older base image than the one configured now, then lists the updates pending in the guest with `softwareupdate --list`, which needs the network and can be slow but downloads nothing. `stop` stops the clone and deletes it, or with `--keep` leaves it stopped. `list` shows the clones and their states.

Clone names start with `agt-`. When only one clone is running, `launch`, `ui`, `trace`, `check` and `stop` use it; otherwise pass `--name`. `agt vm` never stops, deletes or drives the base image, or any VM whose name lacks the prefix.

Settings come from the `vm` key of the project's `.agt/local/config.json` and `.agt/config.json`, then your `~/.config/agt/config.json`; the first file that sets a value wins. Put machine-specific values in your own file and project values in the project's. Environment defaults are layered per variable in the same file order. Command-line assignments override them:

```json
{
  "vm": {
    "home": "/Volumes/VMs/tart",
    "baseImage": "golden-gate",
    "guestUser": "tester",
    "sshKey": "~/.tart/ssh/id_ed25519",
    "knownHosts": "~/.tart/ssh/known_hosts",
    "guestAgt": "/usr/local/bin/agt",
    "scheme": "Bookish",
    "share": ".build/agt/DerivedData/Build/Products/Debug",
    "environment": { "TEST_MUTATION_STORE": "local" }
  }
}
```

The example sets a tart home, a launch environment and a scheme. The other entries show their defaults.

`home` is the folder tart keeps its VMs in. When it is set, `agt vm` runs every tart command with `TART_HOME` set to it, so the base image and clones live there; it must already exist, so an unmounted volume is reported instead of tart starting an empty home. Without it, tart uses its own default, `~/.tart`. It is machine-specific, so set it in your own file. tart keeps its VMs in a `vms` folder inside its home, next to `cache` and `tmp`, and the ssh defaults stay in `~/.tart/ssh` wherever the home is. By default the environment dictionary is empty, and the scheme comes from the first of `validate.schemes`. A relative `share` is relative to the repository; relative `home`, `sshKey` and `knownHosts` paths are relative to your home, and `~` means your home. An empty `home` is an error. ssh and scp use only the configured key and known hosts file, never `~/.ssh`, in batch mode. Clones share the base image's host key but can reuse each other's addresses, so `start` forgets any key recorded for the new clone's address in that file, and the clone's key is accepted on first contact. An agent's sandbox blocks tart and ssh to the clone, so run `agt vm` outside it.

### Links

Check the relative links in a repository's tracked Markdown files:

```shell
agt links
```

Each link whose target does not exist is reported on one line as `file:line` with the destination as written, and the command exits non-zero when there are any. Paths are compared with Git's own listing, including inside checked-out submodules, so a link that differs from its target only by case is broken, as it would be on GitHub. Markdown escapes, character references and percent-encoded paths are decoded, and a leading `/` means the repository root. Inline links and reference definitions can continue onto the next line. Links in fenced code blocks and code spans, including multiline spans, absolute URLs, `mailto:` links and same-document anchors are ignored. A link into a submodule that is not checked out is listed as unverified and does not fail the check.

When a change moves or removes a file, journal entries and reviews that linked to it should keep showing what their author cited. Repair them with:

```shell
agt links --fix-history --dry-run
agt links --fix-history
```

This rewrites broken links only in historical records: the documents under `Extras/Journal` and `Extras/Reviews`, or under the files and folders named after the options. Each broken link becomes a GitHub permalink, `https://github.com/<owner>/<repo>/blob/<commit>/<path>`, with the owner and repository taken from the `origin` remote. Any `#anchor` is kept, and the link text is unchanged.

The commit is the first one on the current branch where the document carried the link and the target existed. The document's renames are followed, and the target is looked for where the link pointed from the document's location at that commit. A link whose spelling was adjusted when its document moved is recognised by the target it named. A link that never resolved uses the parent of the commit that removed the target, and the report says so. A link whose target never existed is left as written and reported as unresolved. Only commits reachable from the current branch are used, so the permalinks survive a merge.

Broken links in other documents are never rewritten. They are reported for a person to point at the target's current home. `--dry-run` prints each link, the commit and path it resolves to, and how, without changing files. History repair needs full history and stops in a shallow clone; run `git fetch --unshallow` first.

### Build and Run

`agt build --scheme Example --workspace Extras/Example/Example.xcworkspace` builds the live checkout for macOS and prints the product path on the last line. The default configuration is Debug. Use `--configuration Release` or `--platform iOS` for another configuration or a generic unsigned device build. Select a project with `--project` instead of a workspace. Without an explicit scheme, a single configured validation scheme or the repository name supplies the default.

`agt run --scheme Example -- -Feature enabled` builds and opens a new macOS app instance. Add `--simulator <UDID>` before `--` to build for a particular booted iOS simulator, install and launch there. An install can replace an existing app with the same identifier. Use `xcrun simctl list devices booted` to find the UDID.

Both commands need an Xcode workspace or project; use `swift run` for a Swift package. They share the checkout lock and DerivedData with targeted validation. Neither produces validation evidence. Launching requires Launch Services or CoreSimulator access under the caller's permissions.

### Format and Validate

To prepare a worktree created by an agent runtime or another tool, run `agt worktree path <name>` from an existing checkout to get the desired absolute path. Create the checkout at that path if the runtime accepts it, leaving submodules uninitialised. Then run `agt worktree prepare <name> <actual-path>` from a checkout of the same repository. It moves the checkout if necessary, initialises submodules recursively, and prepares dependencies. The last output line is the final absolute path. Use it for subsequent work and session attachment. If preparation fails after the move, retry with the retained path in the error.

For standalone creation and preparation:

```shell
agt worktree create dependency-preparation
```

This creates `.worktrees/dependency-preparation` under the main checkout, on the new branch `feature/dependency-preparation`, initialises submodules recursively and runs dependency preparation. The base defaults to the invoking checkout's HEAD; use `--base <revision>` to choose another revision. Names contain lowercase letters, digits and single hyphens between words, up to 64 characters. Existing branches and destinations are rejected, as are bare main repositories, including invocation from their linked checkouts. If `.worktrees/` is not ignored, setup warns without editing `.gitignore`. Uncommitted changes and ignored machine-local configuration are not copied. The command prints an absolute destination; use it for subsequent work. If setup fails after creation, the worktree is retained with a resume instruction.

For an existing checkout, including after changing dependencies or removing validation's checkouts:

```shell
agt prepare
agt prepare --plan
```

Preparation uses the project's validation configuration and shared package/container selection options (`--workspace`, `--project`, `--schemes`, `--package-dirs`, `--no-recursive-packages`). It resolves discovered packages for targeted SwiftPM validation even when the product scheme already covers their tests, plus the Xcode schemes and independent package containers full validation uses. Unchanged submodule examples that discovery leaves unexamined are not prepared. It uses validation's existing scratch and DerivedData paths, evaluates manifests, and may update `Package.resolved`. It does not build targets, run tests or boot simulators. Plan mode performs discovery, which may itself resolve Xcode dependencies, but does not execute the listed resolution steps. Preparation and targeted validation acquire the same checkout lock at `.build/agt/lock`, which survives cleaning. Execution fails promptly if another operation owns those directories. Plan commands wait for ownership. After preparing live inputs, a clean checkout with build inputs also prepares the detached validation pair for its commit. A checkout with uncommitted changes or unpushed submodule commits prepares only live dependencies and says so, as does one whose validation is running. Planning leaves the pair alone. The first committed run can reuse a pristine pair without resetting the index. Switching revisions or leaving extra files may still require Git write access.

Some agent sandboxes protect dependency `.git/config` and `.git/hooks` even inside writable directories. Use the runtime's approval process if `agt worktree prepare`, `agt worktree create` or `agt prepare` needs to run outside the sandbox. The commands run with the permissions of their caller. Repeat dependency preparation after dependency graph changes, switching to revisions needing different dependencies, removing checkout directories or `agt validate --clean`. Run validation separately to build and test the checkout.

Worktree creation handles Git setup; runtime integration is separate. A desktop agent should attach the resulting existing checkout when its runtime supports that, otherwise use the reported absolute path explicitly.

`agt format` and `agt validate` are the standard way to check a Swift repository after a change. They run after every change, so speed comes first: they must add as little friction as possible. Within that constraint, they have two goals.

**Consistent process.** Routine housekeeping, such as formatting and linting, happens the same way every time, so no change skips it and every project follows the same steps.

**Fast, complete verification.** Validation confirms, as quickly as possible, that a change has broken nothing:

- *Fast feedback first.* Build errors should surface as early as possible, so validation starts at the smallest useful scope: the affected module, built for the host platform.
- *Complete coverage after.* A change can also break another platform, an integration between modules, or a test. Full validation builds the whole product for every platform it supports and runs all of its tests.

Formatting and linting are separate from validation. `agt format` formats tracked and untracked Swift files in place, then lints them and fails on any finding that formatting did not fix. Swift files inside a `Resources` directory under `Tests` are treated as fixtures and skipped. Files can opt out with a `// swift-format-ignore-file` comment, and files or directories with `format.exclude`. When installed on `PATH`, `actionlint` also checks `.github/workflows/*.yml` and `.yaml` files, even in repositories without Swift files, and its findings fail too. A missing tool is reported as skipped. Use `agt format --check` to check without editing files.

```shell
agt format
agt validate --target AgentToolsCore  # check live edits to a named target
# Commit the changes before checking the branch.
agt validate                         # check committed changes against main
agt validate --full                  # run the complete configured plan
```

#### Targeted and change-scoped validation

`agt validate --target <name>` builds the named target and runs dependent tests from the development checkout. If no package defines the target, it builds the Xcode scheme of that name for macOS.

Before planning or starting committed validation, `agt` fetches `main` from `origin` when configured. If the fetch fails or takes longer than 30 seconds, it warns and uses the available refs. It selects `origin/main` when local `main` is missing or strictly behind it, keeping local `main` when equal, ahead or diverged. It pins and reports the merge base with the requested commit. This never advances a local branch. Background workers use the pinned comparison.

Bare `agt validate` checks the diff from that baseline to the requested commit. It builds affected targets for macOS and runs dependent tests. A changed test selects its test target. Package manifests, dependency resolutions and submodule updates widen selection to the package. App sources and Xcode build inputs outside packages select the product scheme. With no relevant changes, nothing runs.

Change-scoped and full validation require a clean checkout, including submodules, and every submodule commit must be on a remote branch, since the validation worktree fetches submodules from their remotes. Pushing to a working branch, such as `integration/<app>`, is enough. Each development checkout gets a persistent detached validation worktree under `.build/agt-validation/`. AgentTools updates only that paired checkout and reuses its build outputs. Before switching revisions, it clears the paired Xcode and SwiftPM build products if the switch removes a possible resource, including the old path of a move and a removal inside a submodule. Dependencies that are already checked out stay. This conservative check treats deleted files other than Swift sources and ordinary Markdown as possible resources. It also covers removed Package.swift manifests and Markdown under nested Resources folders. Keep the repository's `.build` directory ignored. The paired worktree's Git metadata and dependencies must be writable under the caller's permissions.

The paired worktree is named `root (validation)` for the primary checkout and `name (validation)` for a linked checkout, where `name` is its directory name.

#### Reusing passes

Committed validation, change-scoped or full, saves each step that passes without warnings. Add `--reuse`, as in `agt validate --full --reuse`, to reuse the passes that still match and run the rest. A reused step prints REUSED with the original commit and UTC date. When a saved pass does not match, the run says what changed, such as the commit or the names of environment variables. The plan always lists the underlying work. Without `--reuse`, or with `--clean`, every selected step runs and replaces its saved pass. Live targeted checks neither save nor reuse passes.

Each paired checkout keeps the latest clean pass per step under `.build/agt-validation/passes`. Matching requires the same parent commit, baseline, configuration, command, working directory, toolchain, host OS and build environment. Proxy settings and variables that identify an agent or terminal session do not count. The default submodule selection remains `changed`. Reuse supplies evidence only. It does not guarantee products are still on disk. Use a fresh run for tests that depend on mutable services, simulator state or external files.

#### Background validation

```shell
agt validate --full --background
agt validate --wait --full
```

`--background` runs the selected committed scope in a detached process. `--status` reports the tested commit, scope and result. `--wait` requires a passing result for the current clean commit. Add `--full` to require full coverage. A change-scoped run with nothing to build or test is recorded as finding nothing, never as a pass, so `--wait` fails for it. Output goes to `.build/agt-validation/background/output.log`.

A new committed run can replace a background run for the same development checkout. Each paired validation worktree is locked from checkout preparation through execution. A background request returns as soon as its worker starts, even while a foreground run holds the checkout; the worker then waits for it. Other pairs and targeted checks use separate build directories and locks.

#### What full validation covers

Full validation builds the product first, then tests it:

1. Every product scheme is built for every platform the product supports, macOS first, to catch compiler errors the fast check missed.
2. Then, platform by platform, it runs the tests of the product schemes whose test action includes tests, and the tests of the Swift packages that are part of the product and that those schemes do not already run.

The product is the Xcode workspace in the repository root, or else its Xcode project, or else its root `Package.swift`. The default product scheme is the one named after the repository, or the root package's scheme when there is no workspace or project. For an Xcode product, the platforms are those its schemes support; a Swift package product is built for macOS unless configured otherwise.

To build a tracked example app in the same snapshot, run `agt validate --full --workspace Extras/Example/Example.xcworkspace --schemes Example` from the package root. Substitute the actual workspace path and scheme. The nested workspace stays out of the default product selection.

Full validation, and change-scoped validation that builds a product scheme, check explicit local package references in `project.xcproj` and `project.pbxproj` before Xcode resolves dependencies. An ignored checkout is absent from the snapshot. Track it as a pinned submodule for committed validation, or use `agt validate --target Example` for a macOS build against the live checkout.

A local Swift package is part of the product when the product uses it: the workspace lists it, a project references it as a local package, it is the root package of a Swift package product, or it is a local path dependency of one of those. Other packages in the repository, such as examples and test fixtures, are not tested. Packages in git submodules are usually standalone products with their own tests, so by default full validation tests them only when the branch has moved the submodule's commit since the pinned baseline. Without a baseline, as in a shallow clone that shares no history with `main`, it tests them all. For `changed`, a moved gitlink is exempt from separate tests only when every edit is a numeric `LastUpgradeVersion` bump in a recognised Xcode scheme header. Unavailable revisions, changes to test actions and mixed edits retain coverage. Product schemes still run their selected tests.

The fastest arrangement is for the product scheme to run every package's tests itself, so the whole product builds once per platform and Xcode runs all the tests together. When a product scheme has a test plan named `Full Validation`, validation runs that plan (`-testPlan "Full Validation"`), leaving the scheme's default plan free for quicker runs in Xcode; otherwise it runs the scheme's default tests. A test plan or scheme lists a package's tests by its `container:` path, and Xcode runs them only when the package is a member of the workspace, skipping them without any message otherwise.

Validation checks this coverage. A package whose test targets a product scheme runs in full, without selecting or skipping individual tests, and which is a workspace member, needs no test step of its own, and `--plan` says it is tested by that scheme. For any other package of the product with tests, validation prints a warning naming the test targets the schemes miss or run only in part, or saying the package is not a workspace member, and then tests the package separately. Packages that the submodule policy leaves untested are not warned about: list their tests in the plan or scheme to run them on every full validation.

A package tested separately runs through a shared scheme for it in the workspace when that scheme runs all of its tests, and the package is a workspace member. Otherwise it runs with SwiftPM on macOS, and on other platforms with `xcodebuild` in the package's own directory, using the scheme Xcode creates for the package; a package with no such scheme is reported as skipped on that platform. A package whose manifest declares platforms is tested only on those, and is reported as skipped on the others. One that declares none is tested on every test platform. Xcode's generated package schemes have a test action only when the package is opened on its own, never inside a workspace, so they are not used through the workspace.

Tests on iOS, tvOS, watchOS, and visionOS use dedicated simulators named `Validation <device> <version>`, such as `Validation iPhone 27.2`. Use separate simulators such as `Test iPhone 27.2` for foreground UI tests, screenshots, and manual checks. Validation reuses its dedicated simulator for the newest installed runtime compatible with the selected Xcode, or creates one on demand. The preferred device models are the newest iPhone Pro Max, 13-inch iPad Pro, Apple TV 4K at 4K, Apple Watch Ultra, and Apple Vision. If the newest runtime has no usable validation simulator after provisioning, validation can use an older dedicated simulator. With no dedicated simulator available for a platform, it reports those tests as skipped.

Xcode products build and test with `xcodebuild`. A Swift package product builds and tests with SwiftPM on macOS, because Xcode runs a package's build plugins only for its all-targets scheme, and with `xcodebuild` on other platforms. Either way, validation trusts package plugins and macros without Xcode's interactive prompt, as `swift build` does.

#### Configuration

Projects configure formatting and validation in `.agt/config.json`, committed, with per-machine overrides in `.agt/local/config.json`, which should be ignored by git. Every key is optional, and command-line options override both files:

```json
{
  "format": {
    "exclude": ["Extras/Legacy"]
  },
  "validate": {
    "schemes": ["App"],
    "platforms": ["macOS", "iOS"],
    "testPlatforms": ["macOS"],
    "testSubmodules": "changed",
    "excludePackages": ["SlowTests"]
  }
}
```

- `format.exclude`: repository-relative files and directories that `agt format` leaves alone.
- `schemes` (`--schemes`): the schemes that build the product.
- `platforms` (`--platforms`): the platforms to build for: `macOS`, `iOS`, `tvOS`, `watchOS`, `visionOS`.
- `testPlatforms` (`--test-platforms`): the platforms to test on; defaults to the build platforms. `["macOS"]` avoids simulators.
- `testSubmodules` (`--test-submodules`): when to test packages in Git submodules: `changed` (the default) when the branch moved the submodule's commit, `always`, or `never`, which omits separate submodule test steps.
- `excludePackages`: packages whose tests never run separately, by package name. The coverage check does not report them.

See what validation would do without running anything: every local package, with how its tests run or why they do not, then each step with its exact command:

```shell
agt validate --plan
```

Each run finishes with a PASS/FAIL/SKIP summary, and STOP for a step interrupted because a newer validation replaced this one. A step is marked `[warnings]` when a compiler or build tool reported a warning. Terminal output is shaped with `--output filtered|quiet|raw` (`filtered` is the default).

Warnings in the repository's own code fail the step, even when the build or tests succeed. That covers any warning about a file in the checkout, including package manifests, the settings of one of its Xcode projects, or one of its packages. Code in submodules counts, and so do packages that the run was not asked to validate. These do not fail:

- **Dependencies:** warnings about packages that the build fetched.
- **Exceptions:** a warning group that the package target's own settings allow in its source files, such as `.treatWarning("DeprecatedDeclaration", as: .warning)`. The run that compiles them names the target and group it allowed. A setting with a condition, such as a platform, is not recognised as an exception, and nor are Xcode targets' settings.
- **Other text:** warnings that name no file, project or package, such as the linker's, and anything printed after the first test starts. These still mark the step `[warnings]`, so it saves no pass to reuse.

Compilers report a warning only when they compile the file, so a second build would look clean. When a build leaves warnings to fix, or is killed before it finishes, the next validation step that builds something discards the build products and starts from scratch. It keeps the dependencies already downloaded. Builds by `agt build` and `agt run` do not fail on warnings, but validation takes them into account. The first validation after upgrading from 4.10 or earlier also starts from scratch, since those versions did not record warnings. For the same reason, `--wait` does not accept a background pass from another version of `agt`.

Validation writes its build products and per-step logs under `.build/agt/` in the repository, so it never shares a build directory with an IDE or with your own builds. Downloads use SwiftPM's and Xcode's standard caches, so they are shared.

Discovery, which finds packages, workspaces, schemes, and the platforms each scheme supports, can take tens of seconds on a large project. Its results are cached in `.build/agt/discovery.json` and reused until a package manifest, `Package.resolved`, Xcode project, workspace, or scheme changes, or `agt` or the selected Xcode changes. `agt validate --clean` discards the cache along with the build products.

Run `agt format --help` or `agt validate --help` for all options.

#### In an agent sandbox

When validation runs inside another sandbox, such as a coding agent's, it detects this and turns off the sandboxes that SwiftPM and Xcode would otherwise start for package manifests, plugins, macros, and build scripts, since those cannot start inside another sandbox.

The agent's sandbox must still allow writes to three locations outside the repository. `agt sandbox configure` adds them to Claude Code's and Codex's user configuration, keeping every other setting, and backs up a file with a `.bak` suffix before changing it:

```shell
agt sandbox configure
```

The three locations are:

- `~/Library/Caches/org.swift.swiftpm`, which Xcode always uses for package manifests, and which validation shares for package downloads.
- The per-user clang module cache, which Xcode uses when a package manifest imports macro support. Find its path with:

  ```shell
  echo "$(getconf DARWIN_USER_CACHE_DIR)clang/ModuleCache"
  ```

- The per-user temporary directory. Foundation stages atomic writes there whatever `TMPDIR` says, so Swift Build cannot save its build manifest, and `xcrun` cannot write its cache, without it. Find its path with:

  ```shell
  getconf DARWIN_USER_TEMP_DIR
  ```

`agt sandbox configure` also allows writes to the Agents checkout that maintenance commands use, `AGENTS_REPO_ROOT` or `~/.local/share/agents`, so agents working in other projects can update the shared guidance. Validation does not need it.

For Claude Code, it also lists `agt` and `rt` in `sandbox.excludedCommands`, by name and by the path Mint installs them at, so Claude runs them outside its sandbox. Writable paths are not enough for full validation: it drives iOS simulators, and no agent sandbox lets a command reach the simulator service. Claude keeps a call sandboxed when any part of it is not excluded, so run `agt` on its own; a `cd … &&` prefix, a pipe or a redirect to a file keeps it inside. Codex runs commands outside its sandbox through allow rules instead, which the Agents repository's shared rules provide.

To configure them by hand for Claude Code, add the paths to `sandbox.filesystem.allowWrite`, and the commands to `sandbox.excludedCommands`, in `~/.claude/settings.json`:

```json
{
  "sandbox": {
    "excludedCommands": ["agt *", "rt *", "/Users/you/.mint/bin/agt *", "/Users/you/.mint/bin/rt *"],
    "filesystem": {
      "allowWrite": ["~/Library/Caches/org.swift.swiftpm", "/var/folders/.../C/clang/ModuleCache", "/var/folders/.../T", "~/.local/share/agents"]
    }
  }
}
```

For Codex, add them to `sandbox_workspace_write.writable_roots` in `~/.codex/config.toml`, using absolute paths:

```toml
sandbox_workspace_write.writable_roots = ["/Users/you/Library/Caches/org.swift.swiftpm", "/var/folders/.../C/clang/ModuleCache", "/var/folders/.../T", "/Users/you/.local/share/agents"]
```

`Extras/Scripts/sandbox-check.sh [repository]` runs validation in a sandbox that allows only these locations, the repository, and temporary directories.

## Development

```shell
agt format
agt validate --full
```

Or directly with SwiftPM:

```shell
swift build
swift test
```

Generate the release test workflow with `swift ci generate`. The `swiftLatest` entry in `.swift-ci.json` selects the latest stable Swift version known to SwiftWorkflowBuilder at generation time. Run the hand-maintained `XcodeCompatibility.yml` manually to check that an Xcode 27 build also runs on macOS 26.
