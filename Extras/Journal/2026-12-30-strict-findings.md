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
