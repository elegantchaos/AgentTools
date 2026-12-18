# 0012: `agt` Places Its Own Files by XDG

- Status: Accepted
- Date: 2026-12-18

## Decision

Files `agt` keeps for the user, outside any project, live in an `agt` folder under the XDG base directory for their kind:

- settings in `$XDG_CONFIG_HOME/agt`, by default `~/.config/agt`; the user's settings file is `config.json` there, shared by every command under its own top-level key;
- persistent data, such as profiles `agt` keeps for other tools, in `$XDG_DATA_HOME/agt`, by default `~/.local/share/agt`;
- state, such as logs and run records that outlive one command, in `$XDG_STATE_HOME/agt`, by default `~/.local/state/agt`;
- caches in `$XDG_CACHE_HOME/agt`, by default `~/.cache/agt`.

A variable that is unset, empty or not an absolute path means its default. `agt` puts nothing directly in the home directory or in `~/Library`, and reads no older location. A setting in the user's settings file may later override the data, state and cache folders, for example to keep them on another volume; the settings file itself always stays in the XDG location.

The rule covers only `agt`'s own files. Files belonging to other tools stay where those tools keep them, per-project files stay in the project, and files that last only as long as one command use the system temporary directory.

## Context

`agt` is a command-line tool used on a handful of machines with one user, so moving files needs no compatibility period. One convention means every new per-user file has an obvious home.
