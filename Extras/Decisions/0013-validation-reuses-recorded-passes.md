# 0013: Validation Reuses Recorded Passes for Identical Inputs

- Status: Accepted
- Date: 2026-12-28

## Decision

Reusing validation evidence is opt-in. Only committed validation may reuse a successful step with matching inputs. A branch name or presence on a default branch is never evidence of success. Keep the changed-submodule policy as the default.

Report reused evidence with its original commit and date. A forced run executes the selected work again. A failed or interrupted attempt cannot leave a previous pass available for that step. Targeted validation always checks live inputs.

## Context

Repeated checks of the same revision can spend most of their time repeating successful work. Requiring a recorded result avoids assuming that every change on a particular branch passed on the selected platform and toolchain.
