# Package Platforms and Workspace Groups

Full validation of [Stack](https://github.com/elegantchaos/stack) failed on every branch with 4.10, because it tested two local packages on iOS that do not build there. The failures had different causes.

- **Platforms.** `StackTools` declares only macOS, but was tested on every platform the product supports. SwiftPM gives an undeclared platform a default minimum version, so the package failed on dependencies that need iOS 26. A package tested separately now runs only on the platforms its manifest declares, and the others appear as skipped, with the reason. A package that declares none is still tested everywhere.
- **Workspace groups.** `Dependencies/Stack` was reported as missing from the workspace, with a warning that Xcode skips its tests. Discovery read every `group:` path as relative to the workspace, but Stack lists the package inside a group with a path of its own. Xcode's result bundles showed that it had run every test bundle the plan listed for that package correctly. Discovery now resolves each path through the groups around it. ActionStatus uses the same layout.

The second fix does not make Stack pass. Its test plan really does miss some of the package's test targets, so the package is still tested separately on iOS, where a macOS-only executable in it does not compile. The warning now names those targets, and correcting the plan in Stack removes the separate step.

## Building Only the Tests

Xcode's all-targets scheme builds every target in a package, including executables that no test uses. Passing `-only-testing` for each test target did not change that. A scheme listing only the test targets did work, but validation would have to generate one. No other package we have combines iOS support with an executable, and the product scheme already avoids the problem, so this was not added.

## Synchronised Folders

Xcode also treats a package inside a synchronised workspace folder as a member. Discovery does not, so it would test such a package separately and warn that it is not a member. None of our workspaces rely on this.
