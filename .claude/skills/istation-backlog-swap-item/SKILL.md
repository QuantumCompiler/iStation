---
name: istation-backlog-swap-item
description: Move one iStation backlog item in Jira — a release into `Maintenance: App`, maintenance back into a release, or one version to another — by changing its parent epic, its `fix-v…` label and its rank, keeping its key, and sweeping every repo doc (ROADMAP first) that names where it sits; the skill resolves which application's queue is meant and asks when it cannot. Use when the user says "move IST-14 into v0.3.0", "push this item to v0.2.0", "make this a maintenance item instead", "swap this item to another version", or "reschedule item X".
---

# Swap an item between releases or maintenance — iStation

Where an item sits in the queue is carried by three Jira fields, never by its identity: its **parent Epic** (its release's, or `Maintenance: App`), its **`fix-v<x.y.z>` label** (the same release as that Epic; none under the maintenance Epic) and its **rank** (its place in the build order). Moving an item therefore changes those fields and nothing else: **its key never changes**, nothing is renumbered, no other item slides, and no file moves (the user's call, 2026-12-10: the markdown backlog's re-identification, `git mv` and spent-id bookkeeping went with it). What remains deliberate is the placement itself, so **this skill runs only on the user's explicit instruction**, and the issue records the move as a dated Decision-log row, the user's call.

## 0. Which application?

**The queue is Jira** (the user's call, 2026-12-10): the space **IST** on `quantumcompiler.atlassian.net`, reached with the Atlassian MCP server exactly as [Reaching the queue](../../../lib/documentation/backlog/README.md#reaching-the-queue) says, and shaped as [How the queue is shaped](../../../lib/documentation/backlog/README.md#how-the-queue-is-shaped) says (an item is an issue, an Epic is a release — titled by its version alone, `v0.2.0` is IST-1, `v0.3.0` IST-2, `v0.4.0` IST-3 — or the standing **`Maintenance: App`** (IST-23), a gate is a "Blocks" link, the build order is Rank, the release is the parent Epic and a `fix-v<x.y.z>` label). **If the server is missing or its calls fail, stop and tell the user** (it is re-authorized with `/mcp`). Never fall back on a document, a memory or git history to decide what is pending, ready or next.

The application still has to be resolved, because it decides two things: the issue's **`queue-<app>` label**, and **which contributor docs bind the work**. iStation's documentation is split by kind, then by platform ([the router](../../../lib/documentation/CLAUDE.md)): `lib/documentation/{assistant,adrs,reference}/<app>/`. Today there is one application, **`darwin`** (label `queue-darwin`): the Apple apps, one Swift package at `lib/src/darwin/` with the macOS app (PS1 and PS2) and the iOS app (PS1). An item that binds one OS alone also carries the label `macos` or `ios`, and that OS's docs sit in the kind's `darwin/macos/` or `darwin/ios/`. A second application gets its own folder in each kind, a router row, a `queue-` label and its own maintenance Epic. Resolve which application this invocation means, and for work that binds one OS which OS, before touching anything, in order:

1. **The arguments.** A Jira key (`IST-<n>`) names its issue: read it (`getJiraIssue`) and take the application from its `queue-` label and the OS from a `macos` or `ios` label. An id from the old markdown backlog (`IST-6e`, `4e`, `M2`) is **not a key** — `IST-6e` is not `IST-6` — and is found by its label (`project = IST AND labels = backlog-ist-6e`: `backlog-` and the old id lowercased; an old track's items by `epic-ist-track-<n>`). A release (the Epic titled by that version) holds every application's work, so its items' `queue-` labels say which. "Maintenance" is `Maintenance: App` (IST-23), today `darwin`'s.
2. **The conversation.** What the work touches: the package, its cores, the apps, their build routines and their tools (`lib/src/darwin/`) are `darwin`'s; a screen, entitlement or setting of one app alone is that OS's (`macos` or `ios`); what both apps share is `darwin` itself.
3. **Still ambiguous? Ask.** One AskUserQuestion — which application, or whether the work binds macOS alone, iOS alone or both apps — before anything is treated as decided. Never guess between them. A request for an application that has no folder yet (a web or Windows app, say) is asked about too, never filed under `darwin`.

Everything below reads the queue from Jira, narrowed by the chosen application's label (`AND labels = queue-<app>`), and reads the rules from the chosen application's contributor docs (`lib/documentation/assistant/<app>/CLAUDE.md` first), which carry the invariants, the clean-room rule first among them. Where this skill says `<app>`, substitute the chosen application's folder name. The [queue page](../../../lib/documentation/backlog/README.md) is the one statement of how the queue works; this skill points at its sections and does not restate them.

## 1. Ground in the live state first

Parallel sessions take and ship items while you work:

1. **Read the moving issue now** (`getJiraIssue`): its status, labels, parent, links and description. A `Done` issue is history and is not moved. An `In Progress` issue belongs to its builder: moving it changes the ground under them, so flag it to the user first and move it only on their word.
2. **Read the destination**: the destination Epic's pending items in rank order (`project = IST AND parent = IST-<n> AND statusCategory != Done ORDER BY Rank ASC`), so the position the user asked for can be expressed as "before" or "after" a named issue. A move into a release with no Epic yet means that Epic is created first — summary the version alone, its description in the epic's panel layout ([Ticket format](../../../lib/documentation/backlog/README.md#ticket-format)), assigned to the user.
3. **Survey the repository's mentions before editing**: grep the item's key word-bounded (`\bIST-14\b`, so `IST-1` does not match `IST-14`) and, for a migrated item, its old id as its `backlog-` label gives it (`backlog-ist-6e` is `IST-6e`), across `lib/documentation/`, the root `CLAUDE.md` and `README.md`, and `.claude/skills/`; then `git status`. List the hits; each becomes a targeted edit.
4. **Bare ids are landmines.** The old `M3` matches the "M3 Max" in MILESTONES' verification lines, `IST-1` matches inside `IST-12` without a word boundary, and a bare track number matches a date's day. Never blind-replace: each occurrence is replaced as part of a longer exact string, word-bounded, or hand-verified first.

## 2. What changes — the destination decides

- **Into a release:** its parent becomes that release's Epic, and it gains that release's `fix-v<x.y.z>` label, replacing any other `fix-` label it carried.
- **Into maintenance:** its parent becomes `Maintenance: App` (IST-23), and its `fix-` label comes off with none replacing it — a maintenance item can be taken any time.
- **Release to release:** its parent becomes the destination release's Epic, and its `fix-` label follows.
- **Into or out of one OS:** an item that comes to bind macOS or iOS alone gains that label; one that stops binding one loses it. Its Constraints, Technical approach and Testing are re-read against that OS's docs (`lib/documentation/assistant/<app>/macos/` or `ios/`), and what no longer holds is said, never moved silently.
- **Every other label stays**: `queue-darwin`, `needs-decision`, `split-first`, and the migration's `backlog-…` and `epic-ist-track-<n>` labels — SPEC, ROADMAP and MILESTONES still cite the old ids.
- **Rank:** where the user said (before or after a named item, first or last in its release); with no position given, last among the destination's pending items.
- **Gates travel with the issue.** "Blocks" links are untouched by a move, but a move can make one absurd: an item now planned for an earlier release than something that blocks it, or ranked above its own blocker. Find these (read the item's links and each other end's `fix-` label and rank) and raise each with the user — move the blocker too, drop the gate, or leave the item where it was — never a silent link edit.

## 3. The move mechanics

All of a piece:

1. **The labels and the parent** (`editJiraIssue`): write back the item's full label list with the one change made, and set the new parent Epic. Subtasks travel with their parent; each one's `fix-` label follows the parent's.
2. **The rank** (`discover` the rank operation, then the `execute*` tool it names): before or after the issue the destination's ordered search named.
3. **The issue's own record**: a dated **Decision-log** row — the move, from where to where, the user's call — and any line that states the old release or maintenance home as a fact (Background in the blue panel, Out of scope and Links in the purple one) rewritten. Read the current description, make the change in that text, rebuild the **whole** description as HTML in the [Ticket format](../../../lib/documentation/backlog/README.md#ticket-format)'s panel layout and send it (`editJiraIssue` with `contentFormat: "html"`) — never a fragment, and never the markdown the connector returns, which would erase the panels. A plain-text comment on the issue says the same in one line, so the move shows in its history.
4. **The Epics' stories**: where a release Epic's description tells how a theme split and names this item, the source Epic's gains a dated sentence that it left and where to, and the destination's that it arrived — each Epic's description read, changed and rebuilt whole as HTML the same way. A source release Epic left with nothing pending is said in the report and left open: it moves to Done when its release ships, and `Maintenance: App` never does.
5. **ROADMAP** (`lib/documentation/assistant/<app>/ROADMAP.md`): the item's line moves to the destination's section — a release under "In progress" or "Planned" ↔ Maintenance — restyled to its neighbours, still naming the same key. Story only: no status, gate or order.
6. **Everything else that places it**: SPEC, the contributor guide, the ADRs (`lib/documentation/adrs/<app>/`), `lib/documentation/reference/<app>/` and the skills, at the surveyed hits that state the item's release as a plan ("lands in v0.2.0"). **MILESTONES** changes only where it carries a forward-looking reference; shipped history is never rewritten. The [queue page](../../../lib/documentation/backlog/README.md) is not edited: it names no item.

## 4. Validate

By reading back, never from memory of what was sent:

- The issue (`getJiraIssue`): the same key; the right parent; exactly the labels intended — one `fix-` label or none, `queue-darwin`, every unrelated label still there; its status and links unchanged; the Decision-log row and the comment present; the description whole, every panel rendered (`getJiraIssue` with `expand: "renderedFields"`: one `<div class="panel"` per panel).
- The destination's ordered search shows it at the position the user gave; the source's no longer shows it. Subtasks carry the parent's labels.
- No gate is left absurd without the user's ruling: for each "is blocked by", the blocker is planned for no later release than the item and ranked above it.
- `python3 lib/scripts/validate_docs.py --repo . lib/documentation` (from the repository root) is clean — every relative link, the skills' included, and the queue page alone under `backlog/` — and every key ROADMAP names exists and is the item its line describes.
- Stale greps: the key sits under its new section and not its old one; no doc still states the old placement except inside dated history.
- If an Edit fails because a parallel session touched the file, re-read the live region and re-anchor — never force the stale version over it. In Jira, re-read the issue immediately before writing its labels or description back.

## 5. Commit, push and report

- **Commit and push** ([Committing and pushing](../../../lib/documentation/assistant/darwin/CLAUDE.md#committing-and-pushing)) the repository edits: one commit on the release branch, staging only this task's paths, its message exactly `v<x.y.z> : Title Case Summary` — no body, no trailers, not even a session's attribution lines — then `git push origin v<x.y.z>`. Never force-push, never push `stable` or a tag; a failed push is reported with its error and left for the user. A move that changed only Jira commits nothing.
- **Report** the key and its title; what changed (release label old → new, Epic old → new, an OS label added or dropped, where it ranks now); the gates the move strained and what was decided about each; the Epics whose stories were updated; every file touched; the dated history recorded; anything deliberately left alone (an `In Progress` item, MILESTONES' shipped history, the migration labels); and the validation results.
