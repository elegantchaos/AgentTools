# Fail on Lint Findings and Warnings

`agt format` reported lint findings and passed, and `agt validate` marked a step `[warnings]` and passed. The shared guidance told agents to treat both as failures, which left the check to whoever read the output. Both commands now fail.

## What Version 4.10 Missed

Changing the exit status alone would not have been enough. Trials with real compilers on Xcode 27.3 found two ways for a warning to go unseen:

- **Coloured output.** SwiftPM colours its diagnostics and links each group to its documentation even when its output is a pipe. The text between the location and `warning:` then no longer matched, so a package step with compiler warnings passed without even the `[warnings]` mark. Terminal sequences are now removed before output is examined or shown.
- **Reused products.** A compiler reports a warning only when it compiles the file. The second of two identical builds printed nothing, and so did a build after another file was added to the same module. A repeated run looked clean, and its pass could be saved for `--reuse`.

The second needs a memory. `.build/agt/products.json` records whether the build products could hide a warning, and validation discards the products when they could. A killed build is judged by the log it left, so that a run stopped by a time limit can carry on from where it was. Products with no record are discarded too, which covers those built by 4.10.

Discarding everything makes each run slow until the warnings are fixed. Deleting only the affected object files would be quicker, but it relies on build system details that differ between SwiftPM and Xcode, and getting them wrong would hide warnings again.

A build that fails with an error did repeat its warnings next time, so an ordinary failure keeps its products. Red and green test runs stay quick.

## What Counts

A warning fails the step when it names a file in the checkout, a target in one of its Xcode projects, or one of its packages. Code in submodules counts. A package target can allow a warning group in its manifest, and the run names what it allowed.

These do not fail, because nothing in their text says that our code is at fault: the linker's warnings, tool notices such as `appintentsmetadataprocessor`, and anything that running tests print. Over 300 earlier logs from several projects held `CoreData: warning:` lines printed by passing tests, which rules out failing on every line that contains `warning:`.

Exceptions in Xcode targets' settings are not recognised. The output does not name the target that a file belongs to, and no project uses one.

## Trials

- A throwaway package last built by 4.10, with its warnings already hidden: the first run failed and named them, and so did a second with nothing changed. After a fix, it passed.
- A target that allows deprecations passed, with the exception reported. The same warning in another target failed.
- An Xcode project, with a deprecated call and an old build setting: `agt build` passed and gave its product, and the validation after it failed on both. The committed full run did the same, then passed and was reused once fixed.
- The macOS apps of Bookish and one other project built from scratch without a warning, and neither had a lint finding. Their tests and simulator builds were not tried.
- `agt` killed while tests ran, with a warning in the test file: the next run found it. Killed without warnings, the products were kept.
- This change's own first draft: the new version failed on a warning in its tests and 4.10 passed it. 4.10 also passed a lint finding.

## Follow-Up, 31 December: Review Of PR 45

[The review](../Reviews/PR45%20Review%202026-12-31.md) ran real compilers against the branch and found ways for a warning in our own code to pass. Rerunning its examples confirmed most of them. What it changed, and corrections to the account above:

- **Killed builds (F2).** Judging a killed build by its log was wrong. The compiler can outlive `agt`, and lines on their way to the log are lost, so an empty log proves nothing. The products are now always discarded. A build that fails, or that `agt` itself interrupts, still finishes its output, and separate trials with SwiftPM and Xcode found every warning in it. Those products are kept when there is no warning.
- **Failed builds.** An ordinary failure keeps the products only when the build had no warnings. The earlier claim, that a build with an error repeats its warnings next time, does not hold for files that did compile.
- **Exceptions (F3, F4).** An exception now covers the files that SwiftPM lists for its target. It used to cover a directory, which another target can share. A setting with a condition is no longer an exception, because the output does not say which platform or configuration a warning came from.
- **Manifests (F5).** SwiftPM caches compiled manifests for the whole user account, and discovery was reading them first and dropping their warnings. Discovery now reads them without that cache and keeps what the compiler said, so every run that uses the package fails until the manifest is fixed. This adds about three quarters of a second for each package, when a manifest or project has changed.
- **Missed forms (F6).** Relative paths from `#sourceLocation` and empty `#warning` messages are recognised. So are warnings in code that a macro wrote, which the review did not cover. Their first line names only the macro, and a following line gives the file.
- **Ownership (F8, F14).** Every package in the checkout is ours, whichever ones the run was asked to validate. `agt build` and `agt run` use the same rules, including exceptions.
- **Links (F1).** Automatic cleaning made an old weakness matter: it followed a symbolic link out of the build folder. A linked directory is now unlinked, and a linked build folder is refused, with `--clean` too.
- **Background passes (F10).** The record of a background run now names the version of `agt`, and `--wait` refuses a pass from another version.
- **Smaller ones.** Text printed by tests cannot fail a step (F11). An unreadable manifest fails the step that needed it, and does not block the next run (F13). Products are discarded only when a step is about to build, so a mistyped target costs nothing (F15). The lint test runs the real linter in both modes (F17).

These were left as they are:

- **Text that imitates a group (F7).** `#warning("todo [#DeprecatedDeclaration]")` passes in a target that already allows deprecations. Nobody writes that by accident.
- **Mixing versions in one checkout (F9).** If 4.10 builds in a checkout between two runs of this version, the second cannot tell. Separate build folders would prevent it, at the cost of leaving the old ones behind, for a problem that ends once 4.10 is gone.
- **Older passes at the same commit (F10, second part).** A background pass still satisfies `--wait` after a later foreground run fails at that commit. That was so before this change.
- **Exceptions in Xcode targets (F12).** Still not recognised. That is the stricter side to err on, and no project uses one.
- **One record for all products (F15, second part).** A warning in one package still discards every build in the checkout.
- **Localised messages (F22) and one parser for both markers (F18).** None of `agt`'s output is localised. The `[warnings]` mark also covers dependencies and tools, so it asks a different question.

The package's own settings (F19) lag behind the Swift guidance and need a change of their own.

None of the 41 package manifests in four projects gives a warning, so the new manifest check fails nothing that exists. One example package cannot be described at all, and validation already skips it.
