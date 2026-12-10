---
name: istation-backlog-investigate-spike
description: Investigate a design question about iStation with evidence, not opinion, and deliver a findings report in chat — walls, measurements, what already works, the Jira issues that would need creating (with their epic and gates), and the user-owned questions. Never builds and never writes to Jira (it only reads the queue); the skill resolves which application the question belongs to and asks when it cannot. Use when the user says "spike this", "investigate whether…", "can iStation do X", "what would it take to…", "how would we add the GPU / CHD / controllers / a Metal renderer", "probe JIT under the App Sandbox", or asks a feasibility or design question before anything is specced.
---

# Investigate a spike — iStation

A spike answers a design question **with evidence, not opinion**. Its deliverable is a findings report in chat that maps each wall to the Jira issue that would remove it, so that when the user later says "execute the spike", the issues practically write themselves. A spike that only reasons from memory of the code is an essay: run the real thing.

## 0. Which application?

**The queue is Jira** (the user's call, 2026-12-10): the space **IST** on `quantumcompiler.atlassian.net`, reached with the Atlassian MCP server exactly as [Reaching the queue](../../../lib/documentation/backlog/README.md#reaching-the-queue) says, and shaped as [How the queue is shaped](../../../lib/documentation/backlog/README.md#how-the-queue-is-shaped) says (an item is an issue, an Epic is a release or the application's standing maintenance, a gate is a "Blocks" link, the build order is Rank, the release is the parent Epic and a `fix-v<x.y.z>` label). **If the server is missing or its calls fail, stop and tell the user** (it is re-authorized with `/mcp`). Never fall back on a document, a memory or git history to decide what is pending, ready or next.

The application still has to be resolved, because it decides two things: the issue's **`queue-<app>` label**, and **which contributor docs bind the work**. iStation's documentation is split by kind, then by platform ([the router](../../../lib/documentation/CLAUDE.md)): `lib/documentation/{assistant,adrs,reference}/<app>/`. Today there is one application, **`darwin`** (label `queue-darwin`): the Apple apps, one Swift package at `lib/src/darwin/` with the macOS app (PS1 and PS2) and the iOS app (PS1); an item that binds one OS alone carries the label `macos` or `ios` as well. A second application gets its own folder in each kind, a row in the router, a `queue-` label and a maintenance epic. Resolve which application this invocation means, and for work that binds one OS which OS, before reading anything else, in order:

1. **The arguments.** A Jira key (`IST-<n>`) names its issue: read it (`getJiraIssue`) and take the application from its `queue-` label and the OS from a `macos` or `ios` label. An id from the old markdown backlog (`IST-6e`) is found by its label (`project = IST AND labels = backlog-ist-6e`: `backlog-` and the old id lowercased; an old track's items by `epic-ist-track-<n>`). A release (`v0.2.0`, the Epic titled by that version) holds every application's work, so its items' `queue-` labels say which. "Maintenance" is one Epic per application — today **`Maintenance: App`** (IST-23).
2. **The conversation.** What the work touches: the package, its cores, the apps, their build routines and their tools (`lib/src/darwin/`) are `darwin`'s; a screen, entitlement or setting of one app alone is that OS's (the `macos` or `ios` label); what both apps share is `darwin` itself.
3. **Still ambiguous? Ask.** One AskUserQuestion — which application, or whether the work binds macOS alone, iOS alone or both apps — before anything is treated as decided. Never guess between them. A request for an application that has no folder yet (a web or Windows app, say) is asked about too, never filed under `darwin`.

Everything below reads the queue from Jira, narrowed by the chosen application's label (`AND labels = queue-<app>`), and reads the rules from the chosen application's contributor docs (`lib/documentation/assistant/<app>/CLAUDE.md` first), which carry the invariants, the clean-room rule first among them. Where this skill says `<app>`, substitute the chosen application's folder name (today always `darwin`). The [queue page](../../../lib/documentation/backlog/README.md) is the one statement of how the queue works; this skill points at its sections and does not restate them.

## 1. What a spike is — and is not

- It **produces a report, and only a report**: walls, measurements, what already works, the issues that would need creating, and the questions only the user can answer.
- It **never builds** code and **writes nothing to Jira** — no issue, Epic, comment, label, link or transition: it only reads the queue — never edits SPEC or ROADMAP, even when the split is obvious, and never saves a write-up file unless the user asks. It changes no file, so it commits nothing.
- **"Execute the spike" means create the issues** — `/istation-backlog-create-spike`, the whole split in one pass; a single stray item can go through `/istation-backlog-create-item` — never implement. Building comes later, through `/istation-backlog-execute-item`.
- **Superpowers** ([Superpowers fits the docs-first lifecycle](../../../lib/documentation/assistant/darwin/CLAUDE.md#superpowers-fits-the-docs-first-lifecycle)): `superpowers:brainstorming` may carry the conversation around a spike, but its write-up is this report: nothing goes to `docs/superpowers/specs/`, and its hard gate's hand-off to `writing-plans` gives way. A throwaway build it offers is a probe in the scratchpad, over a `Sandbox`, never the real home folder or a real game. `superpowers:dispatching-parallel-agents` may run independent probes side by side; each probe's prompt carries the GPL rule and points at no oracle's build folder, and a session that has read a GPL emulator's source dispatches no core work.

## 2. Ground first

1. **The queue, read from Jira** ([the queue page](../../../lib/documentation/backlog/README.md)): what is queued for the application (`project = IST AND labels = queue-<app> AND statusCategory != Done ORDER BY Rank ASC`), the open Epics — the releases and `Maintenance: App` (`project = IST AND issuetype = Epic AND statusCategory != Done`), each release Epic's description telling its themes' stories — and a text search on the question's words (`AND text ~ "…"`): so the report knows which walls a pending issue already owns, and where a split would land (which release's Epic, or `Maintenance: App`; an item for one OS with the `macos` or `ios` label).
2. `lib/documentation/assistant/<app>/CLAUDE.md` — the six `⚠` invariants, the codebase map, the layer law. A design that needs an upward edge, shipped code from a non-permissive source, any reading of a GPL emulator's source or disassembly, a debug tool reaching an App Store build, a Sony file in the repository, a UI import in a view-model, a test touching the real home folder, or a persisted format (settings, memory cards, save states) that stops reading the user's data is colliding with a rule: that collision is a finding.
3. `SPEC.md` — scope and **non-goals** (no GPL emulator's source read or copied, no Sony files, no PS3 core yet, no PS2 on iOS, no Intel Macs, no launching other emulators, Apple platforms only). A collision with a non-goal is itself a finding; changing SPEC is the user's call, made before any items exist.
4. `ROADMAP.md` — the release the question belongs to and its story; and what waits on the user (`project = IST AND labels = needs-decision AND statusCategory != Done`), for open decisions that might interact with the question.
5. **Precedents**: `MILESTONES.md` and the Done issues, `lib/documentation/adrs/<app>/`, `lib/documentation/reference/<app>/`, and prior art — ProjectPSX, Play! and public documentation (psx-spx, ps2tek), never a GPL emulator's source. A shipped item that solved an analog tells you which walls are real.

## 3. Probe the real thing

Prefer a probe over an argument: run the actual code, drive it the way the question implies, or parse the actual sources — and **measure**.

- **Run the actual code**: build it (`cd lib/src/darwin && swift build`), drive the module the question touches from a scratch test or script, parse `Package.swift`'s module rows and the import lines; the console runs from the command line through `lib/src/darwin/tools/istation-run`.
- **Sandbox everything.** Probe scripts and files stay in the scratchpad; promote one into `lib/src/darwin/tests/` only when the user asks to keep it. Files go in a `Sandbox`, programs and images are built in code (`SupportMIPS`, `SupportDiscFixtures`), and nothing reads or writes the real home or Application Support folders. Shell facts: Bash stdin is a pipe (`</dev/null`), macOS has no `timeout` (deadlines inside the script), absolute paths.
- **Play the naive outsider** when the question is "can X be driven by Y" (a disc format, a controller, a file the user imports): try it the way a newcomer would, with no insider shortcuts, and record every wall exactly as it is hit.
- **Real runs are the user's.** A run against the user's games, BIOS files or signing identity is theirs to start, unless they give the files' paths: then each is passed by path where they keep it, never copied or committed, and named in the report only by its size and hash. Building and running the references and oracles on open content (homebrew, ps1-tests, content built in code) is the agent's, under `lib/src/darwin/tools/` or in the scratchpad. A probe that runs an app runs the personal build, "iStation Personal", never the App Store build ([Development runs on the personal channel](../../../lib/documentation/assistant/darwin/CLAUDE.md#development-runs-on-the-personal-channel)).
- **The clean room** (ADR 0013): a GPL oracle (SwanStation, PCSX2) is only built unmodified and run, as a black box — its own debugger, trace and logging first, else LLDB or Frida for guest state only; never open, read or disassemble its source, and never point `revula_disassemble` or `revula_decompile` at it. A session that has read one writes no core code.

## 4. Frame the findings as walls

Number them **W1, W2, …** so the report and the eventual split can cite them. Each has its **evidence** (the command and its output, or `file:line`), the **wall** in one plain sentence, and the **smallest capability that removes it**.

Just as important: record what **already works** with zero changes. A spike that lists only problems hides the shortest path and over-scopes the split.

Quantify: "by frame 600 the two consoles' RAM differs in 1,424 of 2,097,152 bytes, and the shell waits on one GPUSTAT bit" decides an item; "the boot is mostly right" decides nothing.

## 5. Report, then wait

In the final chat message:

1. **The question**, as asked.
2. **Method** — what was run or read, in one short paragraph, naming the sandbox.
3. **Walls**, each with its evidence and the capability that removes it, and the **already-works** list.
4. **The issues that would need to be created** — the walls grouped into right-sized items (one focused session each): for each, a working title, its type (Story, Task or Bug), its application and its OS when it binds one (`macos` or `ios`), its Epic (the release's, by key — or by version when the release has none yet — or `Maintenance: App`, IST-23, for a bug or upkeep), what blocks it (a sibling by working title, or a pending issue by key), the walls it closes, and its layer and module(s) per the codebase map. Note where one root-cause fix collapses several walls, and which walls a pending issue already owns (by key). This list is the hand-off: on "execute", each entry becomes one issue with nothing left to decide but its open questions.
5. **The user-owned questions**, in plain language, each with what it decides — and a recommended default for everything agent-decidable. If the user asks to be interviewed, use AskUserQuestion; otherwise list the questions.

Then **stop**: no issues, items or code until the user says what to execute.
