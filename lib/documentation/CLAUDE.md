# Documentation router

The documentation is split **by kind, then by platform**, so each kind of document sits in one place (the change of 2026-11-14, the user's call: iStation takes the layout of the user's Apogee repository):

| Kind | Holds |
|---|---|
| [`assistant/`](assistant/README.md) | Contributor docs: how to work on each application. Start at its `CLAUDE.md`, then SPEC, ROADMAP, MILESTONES and DEVELOPER |
| [`backlog/`](backlog/README.md) | The work queue: each application's index (its `README.md`) and one document per pending item |
| [`adrs/`](adrs/README.md) | The architecture decision records, dated and append-only |
| [`reference/`](reference/README.md) | The contracts iStation builds against and writes |
| [`design/`](design/README.md) | Each app's design: the prototype, a board per screen and state, its contract with the code, and its tokens, mirrored from a Claude Design canvas |

Inside each kind, one folder per platform:

| Working on | Code | Start at | Backlog | ADRs |
|---|---|---|---|---|
| **The Apple apps**: macOS (PS1 and PS2) and iOS (PS1), one Swift codebase with PlayStation emulators ported from ProjectPSX and Play!, eligible for the App Stores | `lib/src/darwin/` | [`assistant/darwin/CLAUDE.md`](assistant/darwin/CLAUDE.md) | [`backlog/darwin/`](backlog/darwin/README.md) (an item for one OS sits in `macos/` or `ios/`) | [`adrs/darwin/`](adrs/darwin/README.md) |

Facts that cross the boundary:

- **One application today, `darwin`; a second gets its own folder in each kind and a row here.** The cores are modules of the one package, not applications of their own; the macOS and iOS apps are its two app targets, and what binds one OS alone sits in that kind's `darwin/macos/` or `darwin/ios/`.
- **Shipped code comes only from permissive sources** ([ADR 0013](adrs/darwin/shipped-code-derives-only-from-permissive-references.md)): the references (ProjectPSX, Play!) are built and traced locally under `lib/src/darwin/tools/`, never vendored; the GPL oracles (SwanStation, PCSX2) are only built unmodified and run, their source never read.
- **Repo-wide process lives in [`assistant/darwin/CLAUDE.md`](assistant/darwin/CLAUDE.md)**: versioning, the release pipeline, CI and the working process — every task ends with one commit and a push — are recorded there once; a later application's docs state only their own deltas.
- **Every backlog item is written as a ticket**: a `<KEY>-<id> · <title>` heading over a field table that restates its index row (darwin's key is `IST`), in its index's [Document format](backlog/darwin/README.md#document-format). The index is the authority, and a change to a row changes its ticket's header in the same pass.
- **The [backlog overview](backlog/README.md) spans every application**: what is being built now, and the release in progress with its build order. It changes in the same pass as any index, and taking an item marks it in three places — its index row, its ticket's header and the overview.
- **Superpowers works inside the docs-first lifecycle, never beside it**, and **development runs on the personal channel**, never the user's App Store install: both are recorded in [`assistant/darwin/CLAUDE.md`](assistant/darwin/CLAUDE.md#superpowers-fits-the-docs-first-lifecycle).
- **Every application follows the same architecture law**: four layers — Infrastructure, Data, Business, Presentation — dependencies pointing down ([ADR 0024](adrs/darwin/four-layers-and-business-holds-the-session.md)).
- **The docs validator** is `lib/scripts/validate_docs.py`: `python3 lib/scripts/validate_docs.py lib/documentation` checks every application's backlog index, its OS folders included, and every relative link.
