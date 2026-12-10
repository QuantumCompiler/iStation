# The Infrastructure tests

**Mirror.** `tests/infrastructure/<module>/` tests `source/infrastructure/<module>/` ([ADR 0025](../../../../documentation/adrs/darwin/tests-live-in-their-layer-and-the-apps-reach-only-their-own-folders.md)); a new module brings its test directory in the same change.

**Builds as:** one Swift Testing target per module, `Infrastructure<Name>Tests`, depending on its module and its declared support only: a test that imports anything else fails `ArchitectureTests`.

**Support:** `SupportSandbox` (`tests/support/sandbox/`) — a fresh, uniquely named temporary folder per test, removed afterwards, with helpers to write files and folders into it.

**Conventions:** hermetic — no network, nothing written outside the test's `Sandbox`, never the real home folder (`ArchitectureTests` fails on any reach for it), no processes.
- Work on this layer is taken from the Jira queue (space `IST`, via the Atlassian MCP server) as the [queue page](../../../../documentation/backlog/README.md) says; an item is named by its key (`IST-<n>`).

**Depth:** [ADR 0025](../../../../documentation/adrs/darwin/tests-live-in-their-layer-and-the-apps-reach-only-their-own-folders.md) · [ADR 0024](../../../../documentation/adrs/darwin/four-layers-and-business-holds-the-session.md) · [DEVELOPER.md](../../../../documentation/assistant/darwin/DEVELOPER.md) (the test table).
