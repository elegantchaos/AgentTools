# Session Environment For VM Launches

`agt vm launch` passed its variables to `open --env`, which gave them to one process. An unsigned Bookish build launched with `TEST_DATABASE=samples` therefore lost the setting when it was reopened from the desktop, opened its CloudKit store without the entitlement, and trapped in `CKContainer.init`.

`launch` now sets the variables in the clone's desktop session, and each launch replaces the ones the last set. Without that, a later launch with different settings could silently use a store an earlier one chose. The names are kept in a session variable, so the record lasts exactly as long as the variables do.

## Findings

- `launchctl setenv` over ssh changes the ssh login's session, not the desktop's: it reported the value as set, but apps opened on the desktop did not receive it. `launchctl asuser` needs root. A one-off job bootstrapped into `gui/<uid>` runs in the right session without it.
- `launchctl bootstrap` returns before the job has run, so the job reports its status through a named pipe.

## Checks

- The new tests run the commands in a real shell against a stand-in `launchctl`. Three of the four failed first against an empty implementation. The fourth, that variables set by something else are left alone, passed trivially at that point.
- In a clone of `golden-gate`, Leaves kept its variables after being quit and opened without any. A second launch with other variables removed the first launch's, and passed a value holding a quote, `$`, `&` and angle brackets intact. A launch with none left the session clean, with no job or temporary files behind.

macOS restores open apps at login, before any launch has set the variables. A clone restarted with an unsigned build open therefore still crashes it once.
