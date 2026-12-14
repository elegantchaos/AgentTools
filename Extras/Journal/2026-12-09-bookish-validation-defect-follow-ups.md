# Bookish Validation Defect Follow-Ups

[Agents PR #66](https://github.com/elegantchaos/Agents/pull/66) captured two Bookish validation failures to investigate in AgentTools. Both are candidates in the [roadmap](../../ROADMAP.md#current-and-parked-work).

- Xcode bumped `LastUpgradeVersion` in submodule schemes and validation treated the packages as changed. Reproduce the selection with a metadata-only scheme diff and compare it with a test-relevant diff.
- Reused Xcode DerivedData retained a stale iOS resource layout after resources moved between packages. Dozens of tests failed. Compare warm validation after a revision switch with clean validation of the same revision and verify the packaged resources.

The symptoms come from the SG1 work item. This follow-up records acceptance checks. Reproduction, diagnosis and fixes remain open.
