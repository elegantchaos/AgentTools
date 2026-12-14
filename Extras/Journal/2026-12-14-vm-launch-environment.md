# Environment For VM Launches

[PR #29](https://github.com/elegantchaos/AgentTools/pull/29) added repeatable `--env NAME=VALUE` options to `agt vm launch`. Values override `vm.environment` defaults by name, and the existing guest shell quoting preserves each assignment as one argument to `open --env`.

The targeted suite passed all 335 tests. The new CLI launched an ad hoc signed Leaves release build in a disposable clone of `golden-gate` with `TEST_MUTATION_STORE=local`. Leaves stayed running and created the guest's `BookishDatastore/LocalOnly` directory. A second launch confirmed that Leaves received both `TEST_DATABASE=samples` and the development-mode argument from the Bookish guide.

## Review Follow-Up

The [PR #29 review](../Reviews/PR29%20Review%202026-12-14.md) found that a wrong-typed launch default stopped clone cleanup. App launch now loads and validates its defaults separately. The regression test failed before the fix and passed afterwards. A CLI check with stand-ins for Tart and SSH confirmed that a boolean launch default still fails at launch, that clone cleanup proceeds, and that cleanup still refuses the configured base image.
