# VM Base Image Checks And Tart Home

A Bookish session that drives a tart VM for UI checks hit several rough edges on the same day Sam brought the `golden-gate` base image up to macOS 27.3 and Xcode 27.3 and turned off its automatic updates. With updates off, nothing in the image says when it falls behind the host, so `agt` now says it.

## Changes

- `agt vm start` compares the clone's `sw_vers -productVersion` and `/Applications/Xcode.app` short version with the host's macOS and the Xcode `xcode-select -p` selects. An older or missing guest version prints a warning naming both; it never fails the start. Versions compare numerically, so `27.3` equals `27.3.0` and is older than `27.10`.
- `agt vm check` runs the same comparison in a running clone, then `softwareupdate --list`, which lists pending updates and security responses without downloading. It stays out of `start` because it needs the network and is slow.
- `vm.home` names tart's home. When set, every tart command runs with `TART_HOME`; when unset, tart's own `~/.tart` applies. A configured home that does not exist is an error, so an unmounted volume cannot lead tart to start an empty home.
- The user's configuration file moved to the XDG location, `$XDG_CONFIG_HOME/agt/config.json` or `~/.config/agt/config.json`, at Sam's request. No machine had a `~/.agt/config.json` to migrate here; any elsewhere needs moving by hand.
- `agt vm start` refuses while the base image is running, since a copy of a running disk can be caught mid-write, and says when the base image does not exist, pointing at `vm.baseImage` and `vm.home`.
- ssh commands to a clone now allow 30 seconds to connect and finish the handshake; readiness polls keep 5. `agt vm launch` straight after `start` had failed with "Connection timed out during banner exchange", although the readiness check had just used ssh successfully; a retry ten seconds later worked. `ConnectTimeout` also bounds the banner exchange, so a longer one waits out a guest that is slow to answer just after login. Retrying instead was rejected, because a retried command is not always safe to repeat and the streaming `ui` path cannot see ssh's error to decide.
- `agt validate`, `agt prepare` and `agt format` resolve the working tree root with `git rev-parse --show-toplevel`, so they work from a subdirectory. `agt vm` reads project settings from the same root, falling back to the working directory outside a repository. `agt links` uses the same lookup.

`agt vm stop` without `--name` already refuses when several clones exist and lists them. Stopping only the clones started from the current checkout would need agt to record which checkout started each clone, which is more than a small fix, so it was left.

## Checks

Targeted validation of `AgentToolsCore` passed; each new test failed first for the missing behaviour. A built `agt` ran `prepare --plan` from `Sources/AgentToolsCore` and planned for the worktree root, and `vm list` still listed clones from `~/.tart` with no `vm.home`. A live `vm start` refused because Sam had `golden-gate` running, which exercised the new guard; the version warning, `vm check` and the longer ssh timeout still need a run against a stopped base image.

## Tart Home On The Mac Studio

Sam wants VMs on the external volume. tart keeps `vms`, `cache` and `tmp` inside its home, so `vm.home` is `/Volumes/Models/tart`, with his `ipsw` and `share` folders moving in beside them. tart should leave other folders in its home alone, though nobody has checked its source; a `tart list` after the move will show whether it is confused.

## Review Follow-Up

The [PR #31 review](../Reviews/PR31%20Review%202026-12-18.md) raised six findings.

- **2, version attribution:** `vm check` names the clone it read, since a long-running clone may come from an older base image than the configured one. `start` still names the base image.
- **3, stalled probe:** ssh now sends keep-alives every five seconds and gives up after three missed replies, so a guest that stops answering ends the session in about fifteen seconds. A host-side process deadline was not added. The probe runs two local commands that cannot hang while the guest answers, and a deadline would need a new timed runner.
- **4, exact paths:** `GitQuery.line` removes only Git's line terminator. Root lookup, `agt links`' prefix and worktree setup now share it, so a path ending in a space survives.
- **5, empty home:** an empty `vm.home` is an error. The README now says which VM paths resolve against the repository and which against the home directory.
- **6, output order:** `vm check` flushes its own output before streaming `softwareupdate`.
- **1, ownership:** `vm list` and automatic selection now leave out a base image that has the `agt-` prefix. Sam kept the prefix rule in `agt vm` Only Touches Its Own Clones (0011) instead of tracking which clones agt made: a hand-named `agt-` VM is the only case it misses, and a record of clones could drift from tart's own list.

## File Placement

The XDG move for the user settings file grew into `agt` Places Its Own Files by XDG (0012): `agt`'s own per-user files go in `agt` folders under the XDG config, data, state and cache directories. `agt vm start` now keeps tart's log in `~/.local/state/agt/vm` instead of the system temporary directory. `agt claude`'s profile, still under `~/Library/Application Support`, is a roadmap candidate. Sam wants big artefacts off the internal drive; `agt`'s own files are small, so overrides for them wait until they are needed, and per-project build output is the likelier target. `agt` Only Touches Its Own Clones (0011) gained the rule that `start` never clones a running base image.

## Live Check

A clone of the updated `golden-gate`, under `vm.home` on the external volume, started, passed `vm check` and stopped, and its tart log landed in `~/.local/state/agt/vm`. The run caught one bug that the unit tests had missed: with no Xcode in the guest, PlistBuddy prints its "File Doesn't Exist" complaint on standard output, so the missing app was reported as an Xcode with that text as its version. The guest script now reads the plist only if it exists, and a test runs the script against a missing app.

## The Base Image Update

The resize recipe in tart's FAQ deletes the fallback recovery container to grow the main one. After that, the guest's 27.3 update failed at personalisation (MSU error 1256). The update's descriptor includes the system fallback recovery, and an earlier attempt, before the resize, had got past personalisation and failed only for want of space. A fresh copy of the untouched image, with Xcode deleted to make room, took the 27.3 update successfully. On a clone of the updated image, a script grew the disk to 120 GB, copied the recovery container to the end, and rewrote both GPT copies with the same partition types and UUIDs. macOS read the new table, the clone booted, and `diskutil apfs resizeContainer disk0s2 0` grew the main container to 114 GB, with the recovery container kept. The next macOS update will show whether personalisation still works.
