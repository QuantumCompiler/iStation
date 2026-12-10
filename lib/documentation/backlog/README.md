# Backlog

**The work queue lives in Jira, not in this repository** (the user's call, 2026-12-10). Every pending item of the Apple apps is an issue in the Jira space **IST** at [quantumcompiler.atlassian.net](https://quantumcompiler.atlassian.net/jira/software/projects/IST/boards). The markdown tickets, the per-application index and the release overview that used to live in this directory were migrated there on 2026-12-09 and deleted on 2026-12-10. This page is all that remains here: how an agent reads and changes the queue. The [documentation router](../CLAUDE.md) says which application a change belongs to.

Jira is the **only authority** on what is pending, what is ready, what blocks what, what is being built and in what order. Nothing in the repository restates it: [ROADMAP.md](../assistant/darwin/ROADMAP.md) tells each release's story and [MILESTONES.md](../assistant/darwin/MILESTONES.md) records what shipped, and both name a pending item by its Jira key. Never answer "what is next?" from a document; ask Jira.

## Reaching the queue

Use the **Atlassian MCP server** (its tools are named `mcp__atlassian__*`, or as the session lists them), with `cloudId` `quantumcompiler.atlassian.net` and the project key `IST`.

| To do this | Call |
|---|---|
| Find issues | `searchJiraIssuesUsingJql` |
| Read one issue (description, links, attachments) | `getJiraIssue` |
| Create an issue | `createJiraIssue` |
| Change fields (description, labels, parent, summary) | `editJiraIssue` |
| Change status | `transitionJiraIssue` |
| Comment | `addOrEditJiraIssueComment` |
| Anything else (issue links, rank, attachments, deletes) | `discover`, then the `execute*` tool it names |

If the server is missing or its calls fail for authorization, **stop and tell the user** (it is re-authorized with `/mcp`). Never fall back on a document, a memory or git history to decide what to build.

## How the queue is shaped

| In Jira | Means |
|---|---|
| **Epic** | One of two kinds (the user's call, 2026-12-10). **A release**, titled by its version and nothing else (`v0.2.0`): all the feature work planned for that version; its description tells the release's story (its themes and tracks, where each came from, what was measured, how it split). Today they are IST-1 (v0.2.0), IST-2 (v0.3.0) and IST-3 (v0.4.0). **The application's maintenance**, titled `Maintenance: App` (IST-23): bugs and upkeep that belong to no release. A maintenance epic is standing: it never moves to Done. |
| **Story**, **Task**, **Bug** under an epic | One item, sized for one focused session. Story for a new capability, Task for upkeep with no user-visible change, Bug for behaviour that is wrong today. Feature work sits under its release's epic; a bug or upkeep sits under `Maintenance: App`. |
| **Subtask** | One piece of an item that was split (see `split-first`). |
| **Status** | `To Do` (pending), `In Progress` (a session is building it), `Done` (shipped, or cancelled when it also carries `cancelled`). |
| **"Blocks" link** | The gate. `A blocks B` means B cannot start until A is Done. Gates name only pending work, never a cycle. |
| **Rank** | The build order. Higher on the backlog builds first. An interface item (the narrow interface a screen needs) ranks ahead of the screen it gates. |
| **Key** | `IST-<n>` is an item's identity, everywhere: in commits, ROADMAP, MILESTONES and other tickets. |
| **Summary** | The plain title, nothing in front of it: no id, no track number, no application prefix (the user's call, 2026-12-10). The application is the `queue-` label. |
| **Assignee** | The user, on every issue and epic (the user's call, 2026-12-10). A new issue is assigned to them when it is created; the assignee says who owns the work, not which session is building it (that is `In Progress`). |

Labels carry what the space's fields do not:

| Label | Means |
|---|---|
| `queue-darwin` | The application, the Apple apps, and so which contributor docs bind the work ([`assistant/darwin/CLAUDE.md`](../assistant/darwin/CLAUDE.md)). Every issue carries it. |
| `macos`, `ios` | An item for one OS alone (the macOS app or the iOS app). An item for both, or for the shared package, carries neither. |
| `fix-v<x.y.z>` | The release the item is planned for, the same version as its epic's title, kept as a label so a release can be searched. An item under `Maintenance: App` carries none: it belongs to no release and can be taken any time. |
| `needs-decision` | The description's Open questions table holds a `[user]` question. The item cannot be built until the user answers it. |
| `split-first` | Too big for one session, usually because the device behind it (the CD-ROM drive, the SPU, every device's state) has no item of its own yet. It is groomed into Subtasks before anyone builds it; the label comes off when the Subtasks exist, and the item is Done when they all are. |
| `cancelled` | Closed without being built. A comment says why and whose call it was. |
| `backlog-<old-id>`, `epic-ist-track-<n>` | The id an item or track had in the markdown backlog (`backlog-ist-6e`, `epic-ist-track-5`; tracks 5, 6 and 7). SPEC, ROADMAP, MILESTONES and ADR entries written before 2026-12-10 cite those ids (`IST-6e`, "track 6"); find one with `labels = backlog-ist-6e`. New issues do not get them. |
| `backlog-sync` | Left by the 2026-12-09 migration. Harmless. |

## What is ready for work

An item is **ready** when all of these hold: it is `To Do`; it is not an Epic; it carries neither `needs-decision` nor `split-first`; and every issue that blocks it is Done.

1. List the candidates in build order:

   ```
   project = IST AND issuetype != Epic AND statusCategory = "To Do" AND (labels is EMPTY OR labels not in (needs-decision, split-first)) ORDER BY Rank ASC
   ```

   Narrow it with `AND labels = "fix-v0.2.0"` (a release), `AND parent = IST-23` (maintenance), `AND parent = IST-1` (one epic) or `AND labels = ios` (one OS).
2. For each candidate from the top, read its links (`getJiraIssue`, or ask the search for the `issuelinks` field). It is ready when no "is blocked by" link points at an issue that is not Done.
3. **The next item** is the first ready one. When the user names a release or maintenance, it is the first ready one inside that.

Other questions:

| Question | JQL |
|---|---|
| What is being built now? | `project = IST AND status = "In Progress"` |
| What waits on the user? | `project = IST AND labels = needs-decision AND statusCategory != Done` |
| What must be groomed first? | `project = IST AND labels = split-first AND statusCategory != Done` |
| What is left in a release? | `project = IST AND labels = "fix-v0.2.0" AND statusCategory != Done ORDER BY Rank ASC` |
| What shipped in a release? | `project = IST AND labels = "fix-v0.2.0" AND statusCategory = Done` |
| The releases and maintenance | `project = IST AND issuetype = Epic AND statusCategory != Done` |
| Maintenance | `project = IST AND parent = IST-23 AND statusCategory != Done ORDER BY Rank ASC` |
| An item by its old id | `project = IST AND labels = backlog-ist-6e` |

## Lifecycle

1. **Discussed.** A feature is discussed in chat and gets a line in [ROADMAP.md](../assistant/darwin/ROADMAP.md) (and a dated [SPEC.md](../assistant/darwin/SPEC.md) revision if it changes product shape).
2. **Specced.** It becomes a Jira issue under its release's epic, or under `Maintenance: App` (a release with no epic yet gets one first, titled by its version), written in the [ticket format](#ticket-format), with its labels, its "Blocks" links and its rank. The ROADMAP line names the new key.
3. **Taken.** Before anything else, the session that takes it transitions it to `In Progress`, so no other session takes it. Then it resolves the Open questions (every `[user]` one answered by the user, every `[default]` taken and logged) and builds, one item at a time. A session that stops without shipping moves it back to `To Do` and comments on what was left.
4. **Shipped.** The work is recorded in [MILESTONES.md](../assistant/darwin/MILESTONES.md). The issue gets a comment naming the milestone entry and the commit, then moves to `Done`. It is never deleted: Done issues are the record, and boards hide them. Nothing else is touched: an item it blocked becomes ready by that transition alone. A release's epic moves to Done when the release ships; `Maintenance: App` never does.
5. **Cancelled.** Label `cancelled`, a comment with the reason and whose call it was, then `Done`.

Changes made while building go on the ticket, in the same pass: an answered question leaves the Open questions table and becomes a Decision-log row (and `needs-decision` comes off with the last `[user]` question); a new gate is a new "Blocks" link; a moved release is a changed parent epic and `fix-` label.

A run against the user's real games, BIOS files or signing identity is the user's to start: an item that needs one says so in its yellow panel, and the builder prepares the run and records its result rather than starting it, unless the user tells it to make the run and gives it the files' paths (2026-11-14).

## Ticket format

Every description is laid out in Jira's **coloured panels** (the user's preference, 2026-12-10), so a reader finds the same thing in the same colour on every ticket. It is still the **working spec** an agent builds from without asking anyone: the layout never thins the evidence.

| Panel | Jira's name | Holds |
|---|---|---|
| **Blue** | info | **Description**: what is wrong or missing today and what this item delivers, then the user story (a Bug: steps to reproduce, actual result, expected result, from what was actually seen), then the background. |
| **Green** | success | **Acceptance criteria**: observable outcomes, **Given** … **when** … **then** …; a criterion that is not a behaviour (a suite green, a doc updated) stays a plain line. |
| **Yellow** | warning | **Warnings and very important context**: the constraints (the repository invariants the item touches, and its own), and anything that blocks the build. A ticket with a `[user]` question opens this panel by saying it needs a decision; an item labelled `split-first` lists here the Subtasks its grooming must produce. |
| **Purple** | note | **Notes**: out of scope, links (milestones, ADRs, related tickets, the design's boards), and where the ticket came from. |

Between the yellow and the purple panel sit the plain sections, with no panel, because they hold tables and a Jira panel cannot contain one: **Evidence** (numbered: every measurement with its number, probe output, quote and `file:line`, each dated with its method, "measured, not guessed"; root cause, blast radius, what already works and a spike's walls (**W3 — …**) are bold-led items), **Technical approach** (a table: File | Change; prose the table cannot hold; a **Reference.** paragraph for precedents, each deliberate divergence named; **Docs when it ships:**), **Testing** (what each suite pins, and the **Gate:** command), **Open questions** (a table: Question | Status | Answer; one row, `None open`, when empty) and **Decision log** (a table: Date | Decision | Whose call). Jira's own fields carry the type, status, parent, release and gates, so the description does not restate them.

A description is written as **HTML** (`editJiraIssue` / `createJiraIssue` with `contentFormat: "html"`), because markdown cannot express a panel. A Bug's blue panel carries `<h3>Steps to reproduce</h3>`, `<h3>Actual result</h3>` and `<h3>Expected result</h3>` in place of the user story; the yellow panel's "Needs a decision" paragraph is there only while a `[user]` question is open:

```html
<div data-type="panel-info"><h2>Description</h2><p>…</p><h3>User story</h3><p><strong>As</strong> … <strong>I want</strong> … <strong>so that</strong> …</p><h3>Background</h3><p>…</p></div>
<div data-type="panel-success"><h2>Acceptance criteria</h2><ul><li><strong>Given</strong> … <strong>when</strong> … <strong>then</strong> …</li></ul></div>
<div data-type="panel-warning"><h2>Constraints</h2><p><strong>Needs a decision:</strong> …</p><ul><li><strong>The clean room.</strong> …</li></ul></div>
<h2>Evidence</h2><ol><li>…</li></ol>
<h2>Technical approach</h2><table><tr><th>File</th><th>Change</th></tr><tr><td><code>path/to/file</code></td><td>…</td></tr></table><p><strong>Reference.</strong> …</p>
<h2>Testing</h2><ul><li><strong>Suite or check.</strong> …</li><li><strong>Gate:</strong> <code>lib/scripts/cicd.sh --test</code></li></ul>
<h2>Open questions</h2><table><tr><th>Question</th><th>Status</th><th>Answer</th></tr><tr><td>…</td><td><code>[user]</code></td><td>…</td></tr></table>
<h2>Decision log</h2><table><tr><th>Date</th><th>Decision</th><th>Whose call</th></tr><tr><td>YYYY-MM-DD</td><td>…</td><td>the user</td></tr></table>
<div data-type="panel-note"><h2>Notes</h2><h3>Out of scope</h3><ul><li>…</li></ul><h3>Links</h3><ul><li>…</li></ul></div>
```

- **The constraints every ticket names where they apply.** An item that ports, writes or tests a core names **the clean room**: shipped code comes only from ProjectPSX, Play!, iStation's own code and public documentation (psx-spx, ps2tek), a GPL emulator is only run as a black box, its source never opened, and code that is iStation's own says so in its file ([ADR 0013](https://github.com/QuantumCompiler/iStation/blob/stable/lib/documentation/adrs/darwin/shipped-code-derives-only-from-permissive-references.md), [ADR 0014](https://github.com/QuantumCompiler/iStation/blob/stable/lib/documentation/adrs/darwin/own-code-is-mit-and-derived-code-keeps-its-notice.md)). An item that reads, runs or tests discs, BIOS files or games names **Sony's files**: none is committed, bundled or fetched, tests build their images in code inside a `Sandbox`, and a run with the user's own files is the user's to start. An item that draws a pad or a screen names **no Sony marks**. Each names the other invariants it touches (dependencies pointing down, view-models without the UI toolkit, hermetic tests) from the [contributor guide](../assistant/darwin/CLAUDE.md#invariants).
- **What a panel may hold**: paragraphs, headings, lists, code blocks (`<pre><code class="language-…">`). Never a table, a quote or another panel: close the panel, place the table, open the panel again.
- **Reading a ticket back** through the connector returns markdown with the panels flattened: each panel shows only as its heading (`## Description`, `## Acceptance criteria`, …), even though Jira still holds the colours. So a description is never patched in place. To change one, read the current description (never a copy read before another session's edit), make the change in that text, rebuild the **whole** description as HTML in the panel layout above, and send it with `contentFormat: "html"`; sending the markdown back would erase the panels. To check the panels took, read the issue with `expand: "renderedFields"`: the rendered description has one `<div class="panel"` per panel (blue `#deebff`, green `#e3fcef`, yellow `#fffae6`, purple `#eae6ff`).
- **Plain HTML only.** Jira refuses attributes it does not know (`<ol type="1">`, `id`, `style`, a `class` other than a code block's `language-…`): write bare tags.
- **An open question's Status** is `[user]` (a decision only the user can make: it blocks the build, the issue carries `needs-decision`, and the yellow panel opens by saying so), `[default]` (the Answer is the recorded default, in full: the builder takes it and logs it as a dated Decision-log row; the user may veto) or `(consumed decision)` (owned by another ticket, named by key). An answered question leaves the table and becomes a Decision-log row.
- **Nothing the fields carry is written twice.** The type, the status, the release, the parent epic and the gates are Jira's fields, labels and links; scheduling is never written in the description (the release is the `fix-` label, the gates are "Blocks" links, the order is rank). Nothing is invented either: no priority or estimate.
- **Long tickets.** A description that would pass about 30,000 characters keeps every panel and section but moves its Evidence into an attached markdown file, named in the Evidence section.
- **An Epic's description** uses the same colours. Blue: what the release is, its themes and tracks, and for each one when it was opened and from what (a spike, the design's contract, the user's call), the headline measurements and how it split; `Maintenance: App`'s says it serves the Apple apps. Green, a release only: done when every item under it is Done and the release is published. Yellow: what a reader must not miss (a cancelled or reversed decision, a decision waiting on the user; for `Maintenance: App`, that it never moves to Done). Purple: history and the list of items.
- **A comment** is plain text; panels are for descriptions.
- **Whose call** in the Decision log says "the user", never a name.
- **Links to the repository** are full URLs on `stable` (`https://github.com/QuantumCompiler/iStation/blob/stable/…`). A link to another ticket is a smart link, which shows its key, title and status live: `<a href="https://quantumcompiler.atlassian.net/browse/IST-6" data-card-appearance="inline"></a>`. Line references into source code are fine; a reference into another ticket names its section, never a line.

## What stays in the repository

| Document | Holds |
|---|---|
| `assistant/darwin/SPEC.md` | What the Apple apps are, with dated revisions. |
| `assistant/darwin/ROADMAP.md` | Each release's story and its items by key; ideas not yet specced. |
| `assistant/darwin/MILESTONES.md` | What shipped, entry by entry. |
| `adrs/darwin/` | Decisions that bind the code. |
| `design/darwin/` | The apps' design, its boards and its contract with the code; a ticket links the boards it builds. |

None of them carries a status, a gate or a build order.
