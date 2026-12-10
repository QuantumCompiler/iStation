---
name: istation-backlog-swap-version
description: Slide iStation's queued releases by one version in Jira — insert a new version ahead of the queue (retitling the later release epics and bumping every pending issue's `fix-v…` label up, plus every repo doc that names those versions) or collapse a vacated one (sliding everything back down) — with an ordered relabel, an ordered word-bounded scripted replace and the judgment edits a script can't make; the skill resolves which application's queue is meant and asks when it cannot. Use when the user says "insert a v0.2.0 before PS1 games boot", "bump everything after v0.2.0", "we're skipping v0.3.0", "renumber the releases", or "add a patch release ahead of the queue".
---

# Swap versions — iStation

The version scheme is one version per roadmap phase (the Version scheme line of `lib/documentation/assistant/<app>/ROADMAP.md`); the live version is the release branch, and `lib/release/VERSION` names it. A queued release is, in Jira, an **Epic titled by its version alone** and a **`fix-v<x.y.z>` label** on every item planned for it. Inserting a release ahead of queued ones — or removing a vacated one — therefore **retitles each affected release's Epic and relabels every pending issue at and above the affected version by one**, and every repository document that names those versions follows. Keys, parents, links and rank are not touched; there are no directories or track ids to slide (the user's call, 2026-12-10). Versions are identities people plan against and a renumber is a deliberate act, so **this skill runs only on the user's explicit instruction**, and the result records it, dated, as the user's call.

## 0. Which application?

**The queue is Jira** (the user's call, 2026-12-10): the space **IST** on `quantumcompiler.atlassian.net`, reached with the Atlassian MCP server exactly as [Reaching the queue](../../../lib/documentation/backlog/README.md#reaching-the-queue) says, and shaped as [How the queue is shaped](../../../lib/documentation/backlog/README.md#how-the-queue-is-shaped) says (an item is an issue, an Epic is a release — titled by its version alone, `v0.2.0` is IST-1, `v0.3.0` IST-2, `v0.4.0` IST-3 — or the standing **`Maintenance: App`** (IST-23), a gate is a "Blocks" link, the build order is Rank, the release is the parent Epic and a `fix-v<x.y.z>` label). **If the server is missing or its calls fail, stop and tell the user** (it is re-authorized with `/mcp`). Never fall back on a document, a memory or git history to decide what is pending, ready or next.

The application still has to be resolved, because it decides two things: the issue's **`queue-<app>` label**, and **which contributor docs bind the work**. iStation's documentation is split by kind, then by platform ([the router](../../../lib/documentation/CLAUDE.md)): `lib/documentation/{assistant,adrs,reference}/<app>/`. Today there is one application, **`darwin`** (label `queue-darwin`): the Apple apps, one Swift package at `lib/src/darwin/` with the macOS app (PS1 and PS2) and the iOS app (PS1). An item that binds one OS alone also carries the label `macos` or `ios`, and that OS's docs sit in the kind's `darwin/macos/` or `darwin/ios/`. A second application gets its own folder in each kind, a router row, a `queue-` label and its own maintenance Epic. Resolve which application this invocation means, and for work that binds one OS which OS, before touching anything, in order:

1. **The arguments.** A Jira key (`IST-<n>`) names its issue: read it (`getJiraIssue`) and take the application from its `queue-` label and the OS from a `macos` or `ios` label. An id from the old markdown backlog (`IST-6e`, `4e`, `M2`) is **not a key** — `IST-6e` is not `IST-6` — and is found by its label (`project = IST AND labels = backlog-ist-6e`: `backlog-` and the old id lowercased; an old track's items by `epic-ist-track-<n>`). A release (the Epic titled by that version) holds every application's work, so its items' `queue-` labels say which. "Maintenance" is `Maintenance: App` (IST-23), today `darwin`'s.
2. **The conversation.** What the work touches: the package, its cores, the apps, their build routines and their tools (`lib/src/darwin/`) are `darwin`'s; a screen, entitlement or setting of one app alone is that OS's (`macos` or `ios`); what both apps share is `darwin` itself.
3. **Still ambiguous? Ask.** One AskUserQuestion — which application, or whether the work binds macOS alone, iOS alone or both apps — before anything is treated as decided. Never guess between them. A request for an application that has no folder yet (a web or Windows app, say) is asked about too, never filed under `darwin`.

Everything below reads the queue from Jira, narrowed by the chosen application's label (`AND labels = queue-<app>`), and reads the rules from the chosen application's contributor docs (`lib/documentation/assistant/<app>/CLAUDE.md` first), which carry the invariants, the clean-room rule first among them. Where this skill says `<app>`, substitute the chosen application's folder name. The [queue page](../../../lib/documentation/backlog/README.md) is the one statement of how the queue works; this skill points at its sections and does not restate them.

A release holds every application's work under one version. Unless the user said the slide is one application's alone, it covers **every application's issues** on the affected versions; when they did, every search below gains `AND labels = queue-<app>` and the rest is left exactly as it is, and said.

## 1. Ground in the live state first

1. Read ROADMAP, the repo-wide [Versioning](../../../lib/documentation/assistant/darwin/CLAUDE.md#versioning) section, the live branch (`git branch --show-current`), `lib/release/VERSION` and `git status`.
2. **The live, in-progress version is never renumbered without the user saying so explicitly.** If they do, its carriers (`lib/release/VERSION` first, the branch, `MARKETING_VERSION` in `lib/src/darwin/apps/Config/Version.xcconfig`, ROADMAP's "In progress" heading) are `/istation-maintenance-update-release`'s correction, not this skill's.
3. **Nothing released is renumbered**: no affected version has a published tag (`git ls-remote --tags origin 'v*'`: the remote's tags, never only the local ones).
4. **Write down the map from Jira before changing any label.** For each affected version, its Epic's key and its pending issues, Epics and Subtasks included: `project = IST AND labels = "fix-v<x.y.z>" AND statusCategory != Done ORDER BY Rank ASC`, plus the Epic titled by the version (today `v0.2.0` IST-1, `v0.3.0` IST-2, `v0.4.0` IST-3 — confirm against Jira, never this line). Once two versions' labels have been merged by a wrong-order relabel, Jira cannot tell them apart again: this map is the only way back. Keep it in the scratchpad.
5. **Confirm nothing has shipped** under an affected version: `project = IST AND labels = "fix-v<x.y.z>" AND statusCategory = Done` returns nothing but `cancelled` issues, and MILESTONES records nothing under it. **Done issues are never relabelled**: their label is the record of what shipped where. A version with shipped work in the way means stop and tell the user.
6. **Know what is being built**: an affected issue that is `In Progress` belongs to its builder. Its label still changes (the release moved under everyone), but the user is told first.
7. **Removal direction only:** the vacated version holds no pending issue — its items shipped, were cancelled or were moved with `/istation-backlog-swap-item` — before this runs; if it doesn't, stop and say so.
8. **Survey every reference before replacing any**: `grep -rln` the affected range (`v0\.[2-4]\.0`, say) across `lib/documentation/`, the root `CLAUDE.md` and `README.md`, and `.claude/skills/`. List the files; drop the hits that are only examples — the skills' trigger phrases name versions as samples, and the [queue page](../../../lib/documentation/backlog/README.md)'s versions are examples in query text.
9. **Survey Jira's prose too**: `project = IST AND statusCategory != Done AND text ~ "\"v0.3.0\""` for each affected version finds the descriptions and Epic stories that state a version in words. List them; each is a hand edit (§5).

## 2. Confirm the mapping

With the user, one line per version ("v0.2.0 → v0.3.0, v0.3.0 → v0.4.0, …; new v0.2.0: <theme>"), with the keys each carries, before anything moves.

## 3. Relabel and retitle in Jira — order prevents collisions

One version at a time, each completely before the next, from the map of §1:

- **Insert** (versions slide up): **highest first** — `fix-v0.4.0` → `fix-v0.5.0`, then 0.3.0 → 0.4.0, and down to the version vacated for the new release. Bottom-up would pour one release's issues into the next one's label before that one had moved.
- **Remove** (versions slide down): **lowest first** — `fix-v0.3.0` → `fix-v0.2.0`, then 0.4.0 → 0.3.0, and up.

Per issue (`editJiraIssue`): read its current labels and write back the full list with the one `fix-` label replaced, every other label kept (`queue-darwin`, `macos`/`ios`, `needs-decision`, `split-first`, the migration's `backlog-…` and `epic-ist-track-<n>`). Subtasks follow their parents. Each affected release's Epic is **retitled** to its new version (its summary is the version alone; a `fix-` label it carries changes as its items' do). `Maintenance: App` (IST-23) is not touched. After each version, run its old label's search again: it must return no pending issue before the next version starts.

**Parents, links and rank are not touched.** A slide renames releases, their Epics with them; it never reorders, regates or re-parents work. The new version's Epic (insert direction) is not created here: it comes with its first item (`/istation-backlog-create-item`, `/istation-backlog-create-spike`) or by `/istation-backlog-swap-item`.

## 4. The scripted replace in the repository — ordered, word-bounded, case-sensitive

One script over the surveyed files, replacements in the same order as the relabel (descending when bumping up, ascending when collapsing), so a bumped name is never bumped twice: `v0\.3\.0\b` → `v0.4.0` before `v0\.2\.0\b` → `v0.3.0`. Dots escaped and `\b` closing it, so `v0.2.0` never matches inside `v0.2.01`.

- **No pattern touches a key, a bare number or a date**: keys don't move with their version, and nothing may risk the day in `2026-11-14` or `IST-2` inside `IST-23`.
- **Left out of the pass and read by hand after**: MILESTONES and every dated history note. History keeps the version it was made under; only a forward-looking reference there (a pending item's earmark, a shipped spike's pending split) is bumped, as an exact string.
- The [queue page](../../../lib/documentation/backlog/README.md) stays out: its versions are examples in query text, not the queue.

## 5. The judgment edits

- **Jira's prose**, at the hits §1 listed: a release Epic's story that names a version (its summary was retitled in §3), an issue's description that states its version as a fact (Background, Out of scope, Links). Each is read, changed in that text, then rebuilt **whole** as HTML in the [Ticket format](../../../lib/documentation/backlog/README.md#ticket-format)'s panel layout and sent with `editJiraIssue` and `contentFormat: "html"` — never patched, and never the connector's markdown sent back, which would erase the panels; `getJiraIssue` with `expand: "renderedFields"` shows every panel took. Each affected Epic's description also **records the renumber itself**, dated: the former versions and what they became, labels and documents together, the user's call.
- Prose that names a version's theme ("PS1 games boot"), and any narrative the renumber makes false — re-read after the pass and rewritten to stay true.
- The repo-wide [Versioning](../../../lib/documentation/assistant/darwin/CLAUDE.md#versioning) section's list and ROADMAP's Version scheme line.
- ROADMAP: the new release's section and theme paragraph under "Planned" (or the removed one deleted), naming its items by key when it has any; the pass already bumped the surviving headings. Story only — no status, gate or order.
- Anchors the pattern misses: a heading's slug drops the dots (`ROADMAP.md#v020--ps1-games-boot`), so every link to a moved version's heading is re-derived by hand.
- SPEC usually needs only what the script did (a targeted version in a scope line): read its diff and confirm it is exactly that.

## 6. Validate

By reading back, never from memory:

- **Each version holds what the map says**: for every affected version, the pending issues under its new label are exactly the keys the map listed under its old one — same count, same keys — and its Epic's summary is the new version. The vacated version's label (insert) returns no pending issue; the removed version's returns none at all.
- **Nothing else moved**: no `Done` issue changed labels; no issue lost a non-`fix-` label or carries two `fix-` labels; parents, links and each release's ordered search (same keys, same order) are as they were; every edited description still renders every panel.
- **Jira's prose is true**: the text search for each old version, among pending issues, returns only deliberate dated history.
- `python3 lib/scripts/validate_docs.py --repo . lib/documentation` (from the repository root) is clean — every relative link, the skills' included, and the queue page alone under `backlog/`; stray-reference greps for the old version strings return only shipped history and dated notes; each ROADMAP release section names keys whose `fix-` label is that release.
- If an Edit fails because a parallel session touched the file, re-read the live region and re-anchor — never force the stale version over it. In Jira, re-read an issue's labels immediately before writing them back.

## 7. Commit, push and report

- **Commit and push** ([Committing and pushing](../../../lib/documentation/assistant/darwin/CLAUDE.md#committing-and-pushing)): one commit on the release branch, staging only this task's paths, its message exactly `v<x.y.z> : Title Case Summary` — no body, no trailers, not even a session's attribution lines — then `git push origin v<x.y.z>`. Never force-push, never push `stable` or a tag; a failed push is reported with its error and left for the user.
- **Report** the version mapping with how many issues each relabel moved, by key; the Epics retitled and whose stories record the renumber; how many files the scripted pass touched; every hand edit (the rewritten narratives, in the repository and in Jira, especially); what changed in MILESTONES and SPEC and why only that; anything left alone on purpose (`Done` issues, an `In Progress` item whose builder must be told); and the validation results. If an insert's new version has no issues yet, say so — authoring them is `/istation-backlog-create-item`'s.
