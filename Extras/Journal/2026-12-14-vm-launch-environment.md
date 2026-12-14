# Environment For VM Launches

[PR #29](https://github.com/elegantchaos/AgentTools/pull/29) added repeatable `--env NAME=VALUE` options to `agt vm launch`. Values override `vm.environment` defaults by name, and the existing guest shell quoting preserves each assignment as one argument to `open --env`.

The targeted suite passed all 335 tests. The new CLI launched an ad hoc signed Leaves release build in a disposable clone of `golden-gate` with `TEST_MUTATION_STORE=local`. Leaves stayed running and created the guest's `BookishDatastore/LocalOnly` directory. A second launch confirmed that Leaves received both `TEST_DATABASE=samples` and the development-mode argument from the Bookish guide.
