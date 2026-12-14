# Example App Validation

Package developers deliberately keep runnable sample apps under `Extras/Example/` or a similar folder. This gives maintainers a place to exercise the package revision they are working on while keeping the app out of the consumer-facing package surface. Two distinct situations came up during [NavigationFlexiView PR #2](https://github.com/elegantchaos/NavigationFlexiView/pull/2).

## Bundled Example With a Tracked Local Package

NavigationFlexiView at `d1e38a2` contains `Extras/Example/Example.xcworkspace`. Its Xcode project uses the package at the root of the same repository via a relative local reference. With AgentTools 4.6.0, `agt validate --full --plan` from the root listed only the library's macOS build. Workspace auto-discovery looks at the root. The bundled example stays outside the default package validation plan.

From the package root, `agt validate --full --workspace Extras/Example/Example.xcworkspace --schemes Example` built the example for macOS and iOS using the same package snapshot. Check whether the existing flags and project configuration are sufficient once the examples are visible in the documentation or plan. Preserve explicit opt-in and keep consumer-facing package builds separate from developer example apps.

## Standalone Lab With a Machine-Local Package

TwoThreeColumnTest was a standalone precursor to the bundled example. It remains a reproducer for labs that span two repositories. It resolves a local package at the ignored path `Dependencies/NavigationFlexiView`, where the maintainer can pair it with an exact package revision. At lab commit `d06c938`, with the dependency at `d1e38a2`, `agt validate --target TwoThreeColumnTest` built on macOS. `agt validate --full` failed before build with Xcode's generic package resolution error. The AgentTools-owned snapshot cleans ignored files, so the local dependency is absent. An isolated copy with the same dependency revision verified the iOS build and smoke test.

Detect an Xcode local package input that is absent from the committed snapshot and name its project, path, and available validation modes in the error. If committed validation of intentionally paired external checkouts is added, capture an explicit dependency revision and materialise it within owned validation inputs. Follow [decision 0003](../Decisions/0003-validation-does-not-modify-the-project.md) and [decision 0010](../Decisions/0010-agt-owns-worktree-setup-and-dependency-preparation.md) so a live dependency change cannot invalidate the recorded result.

## Acceptance Checks

- Use a root Swift package with a tracked Xcode workspace nested under `Extras/Example/`. The default plan leaves the example out. Explicit selection builds the app for its supported platforms against the same package snapshot. Moving the example to another configured developer folder still works.
- Use a standalone Xcode fixture with an ignored local package reference. The targeted build succeeds with that local dependency. Committed validation either identifies the missing local input before Xcode runs or uses an explicitly captured revision and reports it.
