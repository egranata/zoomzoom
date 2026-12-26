# Project-wide implementation rule

For every implementation milestone and subsequent change, use a separate adversarial review agent independent of the implementation agents. The reviewer must design and execute their own operations based on the requirements and plausible failure modes. Replaying the implementer's checks alone is insufficient. Include boundary conditions, unexpected input sequences and regression cases where applicable. Keep operations within authorized scope and use disposable fixtures for destructive tests.

Record commands, expected and actual outcomes, reproducible failures and untested gates. Return failures to the implementers, have the reviewer rerun checks against the fixes, and disclose any remaining gaps before sign-off. Never mark a blocked check as passing.

## Milestone commits

Keep each approved incremental milestone in its own Git commit. Include the implementation, tests, documentation and independent review evidence for that milestone. Verify the staged diff, exclude local dependencies and build outputs, and report the commit hash. Keep unrelated work separate.
