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
