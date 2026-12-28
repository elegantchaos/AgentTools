# Simulator Recording

The manual command records an explicit simulator for a bounded duration starting from simctl's first frame. Each take has a unique directory. AVFoundation checks for a playable video track and positive duration. Recorded two takes with the same name on a booted test iPad, including an Example relaunch. Automatic UI test capture remains separate.

## Stopping Early

The [PR #36 review](../Reviews/PR36%20Review%202026-12-28.md) found that ending `agt record` with SIGTERM or SIGHUP left `simctl` recording. SIGINT, SIGTERM and SIGHUP now cancel the recording: the recorder is interrupted and waited for, the partial take is removed, and the command exits with the status a shell reports for that signal. The handlers are empty functions, because `simctl` would inherit an ignored signal and might then never see its interrupt. SIGKILL still leaves the recorder running, since no process can handle it. A test with a stand-in recorder first showed the command dying and the stand-in surviving it.

A later run of the test hung. The stand-in had exited, but `Process.waitUntilExit()` never returned: the function had resumed on a different thread from the one that launched the process. The normal end of a recording made the same call. Both now wait for the process's termination handler.
