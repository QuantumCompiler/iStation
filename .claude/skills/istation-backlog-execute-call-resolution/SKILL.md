---
name: istation-backlog-execute-call-resolution
description: Groom a group of iStation's Jira issues (space IST) — a release epic like v0.2.0 or IST-1, the maintenance epic IST-23, one OS's share, or a named set of keys like IST-8 and IST-20 — so they build with nothing left to ask: inventory every open question, ask the user's [user] questions one by one, confirm or veto the [default] rows in rounds, and record every answer as a dated Decision-log row propagated through each ticket, the description rebuilt whole and needs-decision removed with the last [user] row; the skill resolves which application's queue is meant and asks when it cannot. Use when the user says "resolve the open calls", "groom v0.2.0", "answer the questions in the backlog", "clear the [user] calls", "resolve the open questions", "let's decide the open questions", or "get the release ready to build".
---

# Resolve the open questions — iStation

A group of items — a release (its Epic, titled by its version alone; `v0.2.0` is IST-1), the maintenance epic IST-23 (`Maintenance: App`), one OS's share of either, or a named set of keys — groomed until it builds with nothing left to ask. This is the standalone grooming pass: walk every issue in the group, surface every row of its **Open questions** table, and resolve them **one by one**, each answer recorded before the next question is asked. It changes tickets, never code: `/istation-backlog-execute-item` and `/istation-backlog-execute-group` still build, and after this pass their ask-first steps find nothing left to ask.

## 0. Which application?

**The queue is Jira** (the user's call, 2026-12-10): the space **IST** on `quantumcompiler.atlassian.net`, reached with the Atlassian MCP server exactly as [Reaching the queue](../../../lib/documentation/backlog/README.md#reaching-the-queue) says, and shaped as [How the queue is shaped](../../../lib/documentation/backlog/README.md#how-the-queue-is-shaped) says (an item is an issue, an Epic is a release or the standing maintenance epic, a gate is a "Blocks" link, the build order is Rank, the release is the parent Epic and a `fix-v<x.y.z>` label). **If the server is missing or its calls fail, stop and tell the user** (it is re-authorized with `/mcp`). Never fall back on a document, a memory or git history to decide what is pending, ready or open.

The application still has to be resolved, because it decides two things: the issue's **`queue-<app>` label**, and **which contributor docs bind the work**. iStation's documentation is split by kind, then by platform ([the router](../../../lib/documentation/CLAUDE.md)): `lib/documentation/{assistant,adrs,reference}/<app>/`. Today there is one application, **`darwin`** (label `queue-darwin`): the Apple apps, one Swift package at `lib/src/darwin/` with the macOS app (PS1 and PS2) and the iOS app (PS1); an item that binds one OS alone carries the label `macos` or `ios` as well. A second application gets its own folder in each kind, a router row, a `queue-` label and a maintenance epic. Resolve which application this invocation means, and for work that binds one OS which OS, before reading anything else, in order:

1. **The arguments.** A release (`v0.2.0`, or its Epic's key) or "Maintenance" (IST-23) names the group; a release does not name an application by itself — its items' `queue-` labels say which. A Jira key (`IST-<n>`) names its issue: read it and take the application from its `queue-` label and the OS from a `macos` or `ios` label. An id or track from the old markdown backlog is found by its label (`labels = backlog-ist-5h`; a track's items by `epic-ist-track-5`).
2. **The conversation.** What the work touches: the package, its cores, the apps, their build routines and their tools (`lib/src/darwin/`) are `darwin`'s; a screen, entitlement or setting of one app alone is that OS's (`macos` or `ios`); what both apps share is `darwin` itself.
3. **Still ambiguous? Ask.** One AskUserQuestion — which application, or whether the grooming covers macOS alone, iOS alone or both apps — before anything is treated as decided. Never guess between them. A request for an application that has no folder yet (a web or Windows app, say) is asked about too, never filed under `darwin`.

Everything below reads the queue from Jira, narrowed by the chosen application's label (`AND labels = queue-<app>`, today always `queue-darwin`), and reads the rules from the chosen application's contributor docs (`lib/documentation/assistant/<app>/CLAUDE.md` first), which carry the invariants, the clean-room rule first among them. Where this skill says `<app>`, substitute the chosen application's folder name. The [queue page](../../../lib/documentation/backlog/README.md) is the one statement of how the queue works; this skill points at its sections and does not restate them.

## 1. Ground and inventory

- **Name the group as a search.** A release: `project = IST AND issuetype != Epic AND labels = "fix-v0.2.0" AND statusCategory != Done ORDER BY Rank ASC`; maintenance: the same with `parent = IST-23` in place of the label; add `AND labels = macos` (or `ios`) for one OS's share. Epics are not items: they hold no Open questions table.
- **Re-read the live state** and `git status`: parallel sessions take and ship items. An `In Progress` issue belongs to its builder, so its questions are **skipped and said**; one that went `Done` since the user spoke is out of the group.
- Read **every issue in the group** (`getJiraIssue`, the full description — it reads back as markdown, each panel showing only as its heading — and its comments), in rank order.
- Count the Open-questions rows by their Status tag: `[user]` (blocks the build), `[default]` (its Answer the default: taken, recorded, veto-able), `(consumed decision)` (owned by another issue, named by key in its Answer). The `needs-decision` label is a shortcut, not the inventory: `[default]` rows sit in issues without it, and an issue whose label, table and yellow panel's "Needs a decision" line disagree is itself a finding to fix.
- Verify each `(consumed decision)`'s owner is still pending; if it is Done, repoint the citation to its MILESTONES entry — that is its whole resolution.
- Also take the lines of ROADMAP's "Decisions needed" (`lib/documentation/assistant/<app>/ROADMAP.md#decisions-needed`) and any release epic's yellow panel that belong to the group.
- **Show the user the map** before the first question: how many questions, in which issues (by key and title), which are the user's, and what each blocks — the size of the sitting before it starts.

## 2. Resolve, one by one, in build order

In rank order, and within an issue's table top to bottom. **Record each answer before asking the next**: the issues never hold a batch of unwritten decisions.

- **`[user]` rows**: one per AskUserQuestion, in plain language — what it decides and what each option costs — with the ticket's recommendation (its Answer) first. No jargon, no stacking three decisions into one question.
- **`[default]` rows**: confirm or veto, up to four per AskUserQuestion round, "take the default (recommended)" first and the default's own wording (its Answer) shown. A veto becomes the user's call, recorded as such; a confirmation locks the default.
- A question that evidence has made moot (the work shipped differently, the dependency went away) is removed with a dated Decision-log row giving the reason, not asked, and said in the report. The evidence is the repository, the references (ProjectPSX, Play!), public documentation or an oracle run as a black box — never a GPL emulator's source.
- "Skip" is a real answer: the row stays open and tagged, the issue keeps `needs-decision`, and the report lists it as still blocking — never dropped, never guessed.

## 3. Record completely

For every answer, in the issue, immediately. The description is edited as a whole: read the current one (never a copy read before another session's edit), make every change below in that text, then rebuild the **whole** description as HTML in the [ticket format](../../../lib/documentation/backlog/README.md#ticket-format)'s panel layout and send it (`editJiraIssue` with `contentFormat: "html"`) — never a fragment, and never the markdown read back, which flattens the panels and would erase them if sent.

1. A dated **Decision-log** row: the date, what was decided, and whose call — `the user` (never a name), or `default` for a default the user confirmed (`2026-12-10 | Discs are read through the narrow interface only | the user`).
2. The row removed from **Open questions** (a table left empty keeps one `None open` row).
3. **Consequences propagated** to every Constraint, Technical approach file row, Testing line and Acceptance criterion that branched on it — a decision recorded but not propagated is drift wearing a date. A decision another issue consumes is carried into that issue's `(consumed decision)` row too, its description rebuilt the same way.
4. **`needs-decision` comes off with the last `[user]` row**: the full label list written back without it, and in the same description the yellow panel's "Needs a decision" line removed. While one remains, both stay.
5. **Flags elsewhere brought down**: ROADMAP's "Decisions needed" ("answered 2026-12-10"), and a release epic's description that told of the question as open (its yellow panel; the epic's description rebuilt whole as HTML the same way). An answer that changes what must be built first is a new or removed "Blocks" link, made in the same pass; an answer that moves the item to another release is a changed parent Epic and `fix-` label (swap-item's ground, on the user's word).
6. A SPEC-level answer (a non-goal, a principle) changes `lib/documentation/assistant/<app>/SPEC.md` with a dated note.

## 4. Validate, commit and report

- Read every issue of the group back: no `[user]` or `[default]` Status cells left except the deliberate skips and any default left for build time on purpose (say which and why); every answer has its Decision-log row.
- Labels agree with tables: `project = IST AND labels = needs-decision AND statusCategory != Done`, narrowed to the group, returns exactly the issues that still hold a `[user]` row, and exactly those open their yellow panel by saying a decision is needed.
- Nothing tore: each edited description, read with `expand: "renderedFields"`, still has its four panels (one `<div class="panel"` each) and every plain section, with no table inside a panel.
- If a repository doc changed (ROADMAP, SPEC): `python3 lib/scripts/validate_docs.py --repo . lib/documentation` (from the repository root) is clean, and every key a changed line names exists.
- **Commit and push** whatever the repository gained ([Committing and pushing](../../../lib/documentation/assistant/darwin/CLAUDE.md#committing-and-pushing)): one commit on the release branch, staging only this task's paths, its message exactly `v<x.y.z> : Title Case Summary` — no body, no trailers, not even a session's attribution lines — then `git push origin v<x.y.z>`. Never force-push, never push `stable` or a tag; a failed push is reported with its error and left for the user. When only Jira changed, there is nothing to commit: say so.
- Report: each question and its answer, one line each; the Decision-log rows written per issue, by key, and the consequences propagated; the skips (`In Progress` issues, declined questions) and what still blocks what; and the group's state now — ideally "nothing in this group waits on a question".
