# Documentation router

The documentation is split **by kind, then by platform**, so each kind of document sits in one place (the change of 2026-11-14, the user's call: iStation takes the layout of the user's Apogee repository):

| Kind | Holds |
|---|---|
| [`assistant/`](assistant/README.md) | Contributor docs: how to work on each application. Start at its `CLAUDE.md`, then SPEC, ROADMAP, MILESTONES and DEVELOPER |
| [`backlog/`](backlog/README.md) | The work queue is **Jira** (the space `IST`), not files here. One page, `backlog/README.md`, says how an agent reaches the queue, finds what is ready and moves an item through its lifecycle |
| [`adrs/`](adrs/README.md) | The architecture decision records, dated and append-only |
| [`reference/`](reference/README.md) | The contracts iStation builds against and writes |
| [`design/`](design/README.md) | Each app's design: the prototype, a board per screen and state, its contract with the code, and its tokens, mirrored from a Claude Design canvas |

Inside each kind but the backlog, one folder per platform:

| Working on | Code | Start at | Backlog | ADRs |
|---|---|---|---|---|
| **The Apple apps**: macOS (PS1 and PS2) and iOS (PS1), one Swift codebase with PlayStation emulators ported from ProjectPSX and Play!, eligible for the App Stores | `lib/src/darwin/` | [`assistant/darwin/CLAUDE.md`](assistant/darwin/CLAUDE.md) | [Jira](backlog/README.md), label `queue-darwin` (an item for one OS also carries `macos` or `ios`) | [`adrs/darwin/`](adrs/darwin/README.md) |

Facts that cross the boundary:

- **One application today, `darwin`; a second gets its own folder in each kind and a row here.** The cores are modules of the one package, not applications of their own; the macOS and iOS apps are its two app targets, and what binds one OS alone sits in that kind's `darwin/macos/` or `darwin/ios/` (in the Jira queue, an item's `macos` or `ios` label).
- **Shipped code comes only from permissive sources** ([ADR 0013](adrs/darwin/shipped-code-derives-only-from-permissive-references.md)): the references (ProjectPSX, Play!) are built and traced locally under `lib/src/darwin/tools/`, never vendored; the GPL oracles (SwanStation, PCSX2) are only built unmodified and run, their source never read.
- **Repo-wide process lives in [`assistant/darwin/CLAUDE.md`](assistant/darwin/CLAUDE.md)**: versioning, the release pipeline, CI and the working process — every task ends with one commit and a push — are recorded there once; a later application's docs state only their own deltas.
- **The work queue is Jira** (the user's call, 2026-12-10). Every pending item is an issue in the Jira space `IST`; the markdown tickets, the index and the overview are gone. Agents use the Atlassian MCP server to find what is ready ([What is ready for work](backlog/README.md#what-is-ready-for-work)), and Jira is the only authority on status, gates and order: no document here restates them. When Jira cannot be reached, an agent stops and tells the user. [`backlog/README.md`](backlog/README.md) is the one page on reaching the queue, its shape, the lifecycle and the ticket format; the repo-wide rule is the contributor guide's [Where new work is written down](assistant/darwin/CLAUDE.md#where-new-work-is-written-down).
- **Superpowers works inside the docs-first lifecycle, never beside it**, and **development runs on the personal channel**, never the user's App Store install: both are recorded in [`assistant/darwin/CLAUDE.md`](assistant/darwin/CLAUDE.md#superpowers-fits-the-docs-first-lifecycle).
- **Every application follows the same architecture law**: four layers — Infrastructure, Data, Business, Presentation — dependencies pointing down ([ADR 0024](adrs/darwin/four-layers-and-business-holds-the-session.md)).
- **The docs validator** is `lib/scripts/validate_docs.py`: `python3 lib/scripts/validate_docs.py --repo . lib/documentation` (from the repository root) checks every relative link, that the queue page keeps its six sections, and that nothing else sits under `backlog/`.
