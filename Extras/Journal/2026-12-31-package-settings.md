# Match the Shared Swift Settings

AgentTools' own package had older settings than the shared Swift guidance asks of every package. It now declares Swift tools version 6.4, and every target, tests included, turns on Approachable Concurrency and treats all warnings as errors. Default isolation stays unset. The package in `Extras/Fixtures/SwiftPackage` has the same settings.

No source needed changing.

## Why It Matters Here

The release workflow runs SwiftPM directly, so rules that only `agt validate` enforces do not protect this package there. The [review of PR 45](../Reviews/PR45%20Review%202026-12-31.md) pointed this out (F19), and this change closes that finding. A deprecated call added to a test now fails `swift build --build-tests`.

## Where Commands Run

Approachable Concurrency makes an unmarked `async` function stay on its caller's actor. `main()` is async and starts on the main thread, so the change could have moved every command there, where a blocking wait can stall anything that needs the main queue. It did not. ArgumentParser is compiled without the feature, so its own `main()` still moves to the background pool before it calls a command. Sampling `agt validate` before and after the change showed the blocking work on the same pool.

This depends on how ArgumentParser is built. If it turns the feature on, commands will run on the main thread. Nothing in `agt` needs the main actor, and its signal and process sources use global queues, so that should be harmless, but it has not been tried.

## Cost

Mint builds `agt` from source as the root package, so warnings are errors there too. A later Swift version that adds a warning could stop `agt` installing until the cause is fixed. Installing needs Swift 6.4 or later.

## Records

The roadmap and the journal index had fallen behind. The roadmap now lists what is merged and waiting for a release, and the draft decision on `agt script` (0005), which was missing. Nine index lines described finished work as proposed, open or being prepared, and now say how it ended.

With Sam's agreement, the [Validation Design](../Documentation/Validation%20Design.md) is no longer marked as proposed, says that warnings in our own code fail a build, and asks only about sharing the dedicated validation simulators.
