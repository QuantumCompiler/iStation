---
name: istation-maintenance-update-release
description: Advance or correct iStation's live version at a release boundary (the skill resolves which application's docs are meant, today darwin's, and asks when it cannot) — check the release is actually done (its epic in the Jira queue, space IST, has no open child: no issue labelled `fix-v<x.y.z>` left open), then sweep the version's carriers (lib/release/VERSION first, then the release branch, MARKETING_VERSION in lib/src/darwin/apps/Config/Version.xcconfig, ROADMAP, CLAUDE.md) so code, CI and docs agree, close the shipped release's epic and open the next one's, and prepare the pull request into stable whose merge is the release. Use when the user says "cut the release", "release v0.1.0", "bump to v0.2.0", "we're done with this version", "start the next version", or "the version number is wrong".
---

# Update the release — iStation

The release model: each version is built on its own branch `v<x.y.z>` (the user's call, 2026-10-31); `lib/release/VERSION` is the release and the only thing that names one, and **the merge into `stable` is the release**: once a pull request into `stable` merges, CI's `tag and release` job tags the merge commit `v<VERSION>` and publishes a GitHub release of its source (the user's call, 2026-11-14). **Opening and merging that pull request are the user's**, and so is any App Store submission — this skill prepares them and never does them without the user's explicit say.

## 0. Which application?

**The queue is Jira** (the user's call, 2026-12-10): the space **IST** on `quantumcompiler.atlassian.net`, reached with the Atlassian MCP server exactly as [Reaching the queue](../../../lib/documentation/backlog/README.md#reaching-the-queue) says, and shaped as [How the queue is shaped](../../../lib/documentation/backlog/README.md#how-the-queue-is-shaped) says (an item is an issue, an Epic is a release — titled by its version alone, `v0.2.0` is IST-1, `v0.3.0` IST-2, `v0.4.0` IST-3 — or the standing **`Maintenance: App`** (IST-23), a gate is a "Blocks" link, the build order is Rank, the release is the parent Epic and a `fix-v<x.y.z>` label). **If the server is missing or its calls fail, stop and tell the user** (it is re-authorized with `/mcp`). Never fall back on a document, a memory or git history to decide what is pending, ready or next.

The application still has to be resolved, because it decides two things: the issue's **`queue-<app>` label**, and **which contributor docs bind the work**. iStation's documentation is split by kind, then by platform ([the router](../../../lib/documentation/CLAUDE.md)): `lib/documentation/{assistant,adrs,reference}/<app>/`. Today there is one application, **`darwin`** (label `queue-darwin`): the Apple apps, one Swift package at `lib/src/darwin/` with the macOS app (PS1 and PS2) and the iOS app (PS1). An item that binds one OS alone also carries the label `macos` or `ios`, and that OS's docs sit in the kind's `darwin/macos/` or `darwin/ios/`. A second application gets its own folder in each kind, a router row, a `queue-` label and its own maintenance Epic. Resolve which application this invocation means, and for work that binds one OS which OS, before touching anything, in order:

1. **The arguments.** A Jira key (`IST-<n>`) names its issue: read it (`getJiraIssue`) and take the application from its `queue-` label and the OS from a `macos` or `ios` label. An id from the old markdown backlog (`IST-6e`, `4e`, `M2`) is **not a key** — `IST-6e` is not `IST-6` — and is found by its label (`project = IST AND labels = backlog-ist-6e`: `backlog-` and the old id lowercased; an old track's items by `epic-ist-track-<n>`). A release (the Epic titled by that version) holds every application's work, so its items' `queue-` labels say which. "Maintenance" is `Maintenance: App` (IST-23), today `darwin`'s.
2. **The conversation.** What the work touches: the package, its cores, the apps, their build routines and their tools (`lib/src/darwin/`) are `darwin`'s; a screen, entitlement or setting of one app alone is that OS's (`macos` or `ios`); what both apps share is `darwin` itself.
3. **Still ambiguous? Ask.** One AskUserQuestion — which application, or whether the work binds macOS alone, iOS alone or both apps — before anything is treated as decided. Never guess between them. A request for an application that has no folder yet (a web or Windows app, say) is asked about too, never filed under `darwin`.

Everything below reads the queue from Jira, narrowed by the chosen application's label (`AND labels = queue-<app>`), and reads the rules from the chosen application's contributor docs (`lib/documentation/assistant/<app>/CLAUDE.md` first), which carry the invariants, the clean-room rule first among them. Where this skill says `<app>`, substitute the chosen application's folder name. The [queue page](../../../lib/documentation/backlog/README.md) is the one statement of how the queue works; this skill points at its sections and does not restate them.

## 1. Ground

- The live branch: `git branch --show-current` (a `v<x.y.z>` branch).
- The carriers of the live number:
  - **`lib/release/VERSION`** — the release; sweep it first, everything else follows it;
  - the branch name (`lib/scripts/version-check.sh` fails a release branch named for another version);
  - `MARKETING_VERSION` in `lib/src/darwin/apps/Config/Version.xcconfig`, written from `VERSION` by `lib/src/darwin/scripts/build.sh` (and `CURRENT_PROJECT_VERSION`, by hand);
  - `lib/documentation/assistant/<app>/ROADMAP.md`'s "In progress" heading and its Version scheme line;
  - the repo-wide sections of the contributor guide: [Versioning](../../../lib/documentation/assistant/darwin/CLAUDE.md#versioning) ("`v0.1.0` today"), [Committing and pushing](../../../lib/documentation/assistant/darwin/CLAUDE.md#committing-and-pushing) ("today `v0.1.0`") and [Release and Install](../../../lib/documentation/assistant/darwin/CLAUDE.md#release-and-install) ("Today (v0.1.0):"); the root `CLAUDE.md` ("today `v0.1.0`"); and the root `README.md`'s Status ("v0.1.0, …");
  - `.github/workflows/ci.yml` if it names a branch.
- `ArchitectureTests` (`theVersionFollowsTheRelease`) fails while `VERSION`, `MARKETING_VERSION` and ROADMAP's "In progress" heading disagree.
- Search for any other occurrence: `grep -rIn "0\.1\.0" --exclude-dir=.build --exclude-dir=.git --exclude-dir=build --exclude-dir=DerivedData --exclude-dir=worktrees .` — a tool's own version (`tools/jit-probe/Info.plist`) and "v<x.y.z> item" notes are history, not carriers

## 2. Gate: is the release actually done?

Asked of Jira now, never of a document or an earlier answer:

```
project = IST AND labels = "fix-v<x.y.z>" AND statusCategory != Done ORDER BY Rank ASC
project = IST AND parent = <the release's Epic> AND statusCategory != Done
```

Both return nothing: every item under the release's Epic shipped (`Done`, its MILESTONES entry naming its key, a comment naming the entry and the commit), was cancelled (`cancelled`, then `Done`), or was moved to another release with `/istation-backlog-swap-item` by the user's word. Issues still listed mean the release waits, or the user moves them — ask, never relabel on your own initiative. Also: the release's ROADMAP gate line is ticked, and `/istation-maintenance-update-documents` has run clean. If not, report what remains, by key, and stop. A release planned before the queue moved to Jira (2026-12-10) may have no Epic: then the gate is the label search alone, plus MILESTONES and ROADMAP reading complete.

## 3. Sweep the carriers

For a release: ROADMAP's section stays under "In progress", every line ticked and linked to its milestones — `theVersionFollowsTheRelease` holds its heading to `lib/release/VERSION` until the next version starts; MILESTONES' entries reference the version.

For the next version, in its branch's first commit: `lib/release/VERSION` bumped first; ROADMAP's shipped section moved out of "In progress" into a `## Shipped` section between it and "Planned" (created with the first release), and the next version's section moved up from "Planned"; then `MARKETING_VERSION` in `Version.xcconfig` follows it (`lib/src/darwin/scripts/build.sh` writes it, or set it by hand to the same number) and `CURRENT_PROJECT_VERSION` is incremented; every "today" in CLAUDE.md and the root CLAUDE.md, and the root `README.md`'s Status, updated. The [queue page](../../../lib/documentation/backlog/README.md) is not edited: its versions are examples in query text.

For a correction: every carrier made to agree.

**In Jira, the roll closes one Epic and opens another** — nothing is relabelled, and no item moves: the shipped release's issues are already `Done` under their `fix-` label, and the next release's are already there under theirs, which makes them the bare-"Continue" queue.

- **When the release ships** (the merge into `stable` has published it, or the user says to close it now): the shipped release's Epic — titled by its version — gets a plain-text comment naming the release (its tag and the release notes) and moves to `Done`. If its description still tells the release as open, it is read, changed in that text and rebuilt **whole** as HTML in the epic's panel layout ([Ticket format](../../../lib/documentation/backlog/README.md#ticket-format)), sent with `contentFormat: "html"` and checked with `expand: "renderedFields"`.
- **The next version's Epic**: if the new in-development version has none, one is created — type Epic, summary the version alone ([How the queue is shaped](../../../lib/documentation/backlog/README.md#how-the-queue-is-shaped)), its description in the epic's panel layout as HTML, assigned to the user.
- **`Maintenance: App` (IST-23) never moves to Done**, at any release.

## 4. Validate

- `python3 lib/scripts/validate_docs.py --repo . lib/documentation` (from the repository root): every relative link, the skills' included, and the queue page alone under `backlog/`; then by reading Jira back: the gate's searches still return nothing, the shipped Epic is `Done` with its comment (once the release shipped), the next version's Epic exists with its panels rendered, `Maintenance: App` is still open, and the pending keys ROADMAP's new "In progress" section names carry that release's `fix-` label.
- `cd lib/src/darwin && swift build --explicit-target-dependency-import-check=error && swift test`
- `lib/scripts/version-check.sh` (from the repository root): it says what merging into `stable` would publish, and fails if the release is already out or the branch disagrees.
- `lib/scripts/pr-ci.sh --uncommitted` (from the repository root) passes: CI's pull-request jobs on the test merge into `stable`, the sweep included, before the pull request is opened.
- `cd lib/src/darwin && ./scripts/build.sh appstore macOS && defaults read "$PWD/build/macOS/iStation.xcarchive/Products/Applications/iStation.app/Contents/Info.plist" CFBundleShortVersionString` prints the new number: `build.sh` writes `MARKETING_VERSION` from `lib/release/VERSION`, then archives into `build/macOS/iStation.xcarchive`. Run it with `ISTATION_TEAM_ID` unset, so the archive is not signed for distribution (macOS: ad-hoc, as `archive-appstore.sh` says); signing with the user's team is the user's.

## 5. Prepare, then hand over

**Commit and push the sweep yourself** ([Committing and pushing](../../../lib/documentation/assistant/darwin/CLAUDE.md#committing-and-pushing)): one commit, staging only this task's paths, its message exactly `v<x.y.z> : Title Case Summary` — no body, no trailers, not even a session's attribution lines — then `git push origin v<x.y.z>`. Never force-push, never push `stable` or a tag (the tag is CI's, at the merge); a failed push is reported with its error and left for the user. Then give the user the exact commands, each in its own block, for what is theirs to run: open the pull request from the release branch into `stable` (`gh pr create --base stable --head v<x.y.z>`), then merge it once CI passes — the merge is the release, and CI tags and publishes it (`lib/scripts/release-from-pr.sh <pr>` rehearses that from a checkout). Once the merge has published, the next version is this skill's again ("start the next version"): the `v<next>` branch cut from the merged `stable`, its first commit bumping `lib/release/VERSION` and the carriers per §3, pushed with `git push -u origin v<next>`. Report what was swept, what the gate found in Jira (by key) and how it was resolved, the Epics closed and opened, the validation results, and those commands.
