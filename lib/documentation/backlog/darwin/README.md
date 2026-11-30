# iStation — Backlog

**The work queue: one ticket per work item.** Every feature and fix that has been discussed and specced but **not yet built** — the layer between the loose ideas in [ROADMAP.md](../../assistant/darwin/ROADMAP.md) and the shipped record in [MILESTONES.md](../../assistant/darwin/MILESTONES.md). There is no separate TODO file: an agent takes an item from the index below and **implements it straight from its ticket**. The release-by-release view across every application is the [backlog overview](../README.md); this index is the authority on its rows, and every change to it reaches the overview in the same pass ([Keeping this page true](../README.md#keeping-this-page-true)).

## Lifecycle

1. A feature is **discussed in chat** and gets a line on [ROADMAP.md](../../assistant/darwin/ROADMAP.md) (and a [SPEC.md](../../assistant/darwin/SPEC.md) revision if it changes product shape).
2. Once specced — files, decisions, open questions — it gets **its own ticket in its table's subdirectory** (`architecture/`, `maintenance/`, `v<x.y.z>/`, or the same under `macos/` or `ios/` for one OS; kebab-case filename), written in the [Document format](#document-format), listed in the index in build order. The subdirectory is created with a table's first item. The same pass adds it to the [backlog overview](../README.md#keeping-this-page-true): its release's section (an item of the release in progress also joins **The build order** at its step), or its track's line under Later releases.
3. When an agent **takes** it (named, or via bare "Continue": the topmost 🟢 row of the earliest version table), it is marked taken first, in three places — its index row 🚧, its header's Status (🚧 In progress), and its row in the [backlog overview](../README.md#keeping-this-page-true) (Status 🚧, listed under **Being built now**) — then its **Open questions** are resolved, and the ticket **is** the working spec. One item at a time.
4. When it **ships**, the work is recorded in MILESTONES.md and the ticket is **deleted, with its index row** — a completed item never remains here. In the same pass, every item it gated has its index row and its ticket's header updated: **Blocked by** loses the shipped id, **Status** turns 🟢 Ready when that was its last gate, and the shipped id leaves any **Blocks**. Its row leaves the overview too, with the counts, "can start today" and **The build order**'s steps worked out again.
5. When a **version's table empties**, it is retired at the pre-merge docs pass. The standing **Architecture** and **Maintenance** tables are never retired.

**The standing invariant:** every document in this directory is pending work.

## Document format

Every item reads like a ticket in markdown: a header of fields, then a story, the evidence, and tables for the files, the open questions and the decisions. It is still the **working spec** an agent builds from without asking anyone. Sections in this order; omit one only when it is genuinely empty (the Open questions table instead holds one row, `None open`):

```markdown
# IST-<id> · <Item title>

| Field | Value |
|---|---|
| **Type** | <🐞 Bug · ✨ Feature · 🛠️ Task> |
| **Project** | iStation: the Apple apps |
| **Status** | <the index row's Status: 🟢 Ready · 🔒 Blocked · 🚧 In progress · ❌ Cancelled> |
| **Fix version** | <vX.Y.Z · Maintenance (any time) · Architecture> |
| **Component** | <the area it changes: a module, a command family, a screen> |
| **Labels** | <2–4 kebab-case labels in backticks; `split-first` when the item is split first> |
| **Epic** | <Track N · <the track's name>, or — for a table with no track> |
| **Blocked by** | <each gate, linked> or — |
| **Blocks** | <each item gated on this one, linked> or — |
| **Reporter** | <who or what raised it: the user, a spike (dated), an audit, a bug report> |
| **Created** | <YYYY-MM-DD: the earliest date the document records> |

---

## Summary

<One to three sentences: what is wrong or missing, and what the item delivers.>

## Description

### User story

**As** <who>, **I want** <the capability>, **so that** <the outcome>.

### Steps to reproduce

<🐞 Bug only, from what was actually seen: 1. … 2. …>

### Actual result

<🐞 Bug only.>

### Expected result

<🐞 Bug only.>

### Background

<The context that is not evidence: history, how the item came about, the design's shape in prose.>

### Evidence

<Numbered: every measurement, probe, quote and `file:line`, each dated with its method ("measured, not guessed"). Root cause, blast radius, what already works and a spike's walls (**W3 — …**) are bold-led items here.>

### Split first

<Only when the item is marked split first: the sub-documents the grooming must produce.>

## Acceptance criteria

- [ ] **Given** <state>, **when** <action>, **then** <observable outcome that means "done">.
- [ ] <A criterion that is not a behaviour — suite green, a doc updated — stays a plain check.>

## Constraints

- **<Short name.>** <A rule the design must not violate: an invariant it touches, compatibility it must keep, with its ADR or source.>

## Technical approach

Paths under `<common root>`. <one line, when the paths share one>

| File | Change |
|---|---|
| `path/to/file` | <what changes there> |

<Prose the table cannot hold: an interface sketch, a protocol shape, a worked example.>

**Reference.** <Optional: the in-house precedents and external prior art, with each deliberate divergence.>

**Docs when it ships:** <Optional: the documents the build updates.>

## Testing

<One line on the hermetic rule, when one applies.>

- **<Test suite or check.>** <What it pins so the change can't regress silently.>
- **Gate:** <the command that proves it, when the item names one.>

## Open questions

| Question | Status | Answer |
|---|---|---|
| <a question to resolve before building> | `[user]` · `[default]` · `(consumed decision)` | <the recommendation, the default in full, or the item that owns it> |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| <YYYY-MM-DD> | <a decision and its reason> | <the user · default · the spec · the spike · the item's build · —> |

## Out of scope

- <each exclusion>

## Links

- **Blocked by:** … · **Blocks:** … · **Sibling:** … · **Relates to:** … · **Reverses / Follows from / Follow-on:** …
```

- **The key** names the queue: `IST` here, followed by the item's id from the index (`IST-1a`, `IST-M3`). The title words are the index row's.
- **The header restates the index row.** Status, Fix version, Blocked by and Blocks say what the row says; **the index stays the authority**, so any change to a row (a status, a move to another table, a gate added or satisfied) changes the ticket's header in the same pass, with the Epic and the key-id title when a move changes them.
- **The Status cell of an open question** is one of three tags: `[user]` (a genuinely user-owned decision: **blocks the build** until answered); `[default]` (the Answer is the recorded default: the agent takes it, records it as a dated Decision-log row, and the user may veto); `(consumed decision)` (owned by another item, named in the Answer). An answered question leaves the table and becomes a Decision-log row.
- **Type** is 🐞 Bug for behaviour that is wrong today, ✨ Feature for a new capability, 🛠️ Task for upkeep with no user-visible change. A bug's steps come only from what was actually seen.
- **Line references into other backlog documents** name the document and its section, never a line number, since documents are re-shaped; line references into source code stay.
- **Whose call** says "the user", never a name.

## Index

**One table per destination, every table in one shape**: the standing **Architecture** table (`A1, A2, …`, Version `arch.`) and **Maintenance** table (`M1, M2, …`, Version `maint.`) first, then one table per version, nearest release first.

| Column | Contents |
|---|---|
| **#** | The item's identity, never reused. A release item takes a track number and letter (`1a, 1b, …`): joining a release whose pending items share a track, it takes that track's next letter ever assigned; a new theme takes the next track number ever used. Standing items take the next `M<n>`/`A<n>`. |
| **Item** | Plain title — em dash — one-line description. |
| **Version** | The release, or `arch.`/`maint.` — kept in every table so a row keeps its meaning when it moves. |
| **File** | The ticket, linked into its table's subdirectory. |
| **Status** | 🟢 workable now · 🔒 blocked on the ids named (another application's as `<folder> <id>`, its backlog folder's name, e.g. `backend 3a`) · 🚧 in progress · ❌ cancelled. |

Rows are in suggested build order (across every application, the [backlog overview](../README.md#the-build-order)'s **The build order** sorts the release in progress into steps). **Gates** name only pending items; an item builds on everything shipped plus its gate chain; no cycles. **Split first** items are groomed into their sub-documents before anyone builds. Moving an item between tables is a `git mv`, its row, its Version cell, its header and its links. Same-table links are bare filenames; cross-table links `../<table-dir>/<file>`; links out of the backlog climb to `lib/documentation/` — `../../../assistant/darwin/…` from a table's directory, one `../` more from an OS folder's (`macos/`, `ios/`, which hold an item for one OS alone, listed in this same index; this index itself: `../../assistant/darwin/…`).

**Ids spent so far:** track 1 (`1a`), track 2 (`2a`–`2e`, cancelled), track 3 (`3a`–`3g`), track 4 (`4a`–`4f`), track 5 (`5a`–`5o`), track 6 (`6a`–`6j`), track 7 (`7a`–`7c`), track 8 (`8a`–`8d`); `M1`, `M2` (cancelled), `M3`, `M4`; `A1` (cancelled), `A2`.

### Architecture

The structural reshaping queue, claimable by name at any time. A1 (licence tags for GPL modules) was cancelled the day it was written, 2026-11-07, when the App Store brief made all shipped code permissive. A2 comes from that brief: [ADR 0014](../../adrs/darwin/own-code-is-mit-and-derived-code-keeps-its-notice.md) makes iStation's own code MIT and requires every ported file to keep its reference's notice; A2 gave that its check before the first ported module (3e), and shipped 2026-11-07 ([Milestone H](../../assistant/darwin/MILESTONES.md#milestone-h--provenance-headers-and-notices)); the table is empty.

| # | Item | Version | File | Status |
|---|---|---|---|---|

### Maintenance

The release-agnostic upkeep queue — bugs, polish, performance, developer ergonomics — claimable by name at any time. M1 (an unreadable library file) and M2 (the emulator chooser's start folder) belonged to the library app and were cancelled with it, 2026-11-07. M3 and M4 came from one investigation, 2026-11-29, of 5b's real-clock session test, which failed on loaded machines during v0.1.0's group run. Both shipped the same day ([Milestone Z](../../assistant/darwin/MILESTONES.md#milestone-z--the-personal-builds-speed-and-the-real-clock-test)).
- **M4:** the macOS personal build, with every module at `-Onone`, ran a console looping in RAM at 18 frames a second. The cores now compile at `-O` in every build, and the app runs that console at 60.
- **M3:** in the debug build `swift test` runs, a frame of the test's BIOS cost 2.5 times its sixtieth, so the test measured the interpreter, not the pace. It now runs a BIOS idling in ROM, keeps its ceiling, drops its floor, and has a loaded twin.

The table is empty.

| # | Item | Version | File | Status |
|---|---|---|---|---|

### v0.1.0

**Tracks 5 and 6: the app's design, then the interface it needs.** On 2026-11-21 the Apple apps were designed as a Claude Design canvas, [iStation App Design](https://claude.ai/artifact/LA2jv631Ar184Dviuju8hu), mirrored in [`design/darwin/`](../../design/darwin/README.md). It holds one prototype driven by a clock and 65 boards (66 since 5c drew the no-shell refusal), one per screen and state, each mounting the prototype at a named start. Its Contract page maps every part to what backs it: of 54 rows, 12 are ready, 14 the app does from what exists, 25 are gaps and 3 still need verifying (17, 15, 19 and 3 once 6a closed G5, G6 and G10; 22, 10, 19 and 3 once 5c landed; 30, 4, 17 and 3 once 5d landed; 31, 3, 17 and 3 once 5e landed). It numbers 13 gaps (G1–G13), each with the additive change that closes it and what the app draws until then; the **Today** boards draw those fallbacks.

The ready rows were checked against the backend that day with content built in code, never a Sony file. A probe package linking `PS1Core` and `EmuKit` by path showed `PS1Console` powering on, running 60 frames in 0.014 s and refusing 1,000 bytes with `biosSize(1000)`; the macOS app carries six acknowledgements and the iOS app two. `istation-run` (release) recorded 136 M instructions/s on its CPU-check image, exit 3 for an EXE that never started, and "first divergence at record 0 of 56689 and 56625: word" for two different images. The disc readers' tests passed. The design's own checks (`design/darwin/tools/check.mjs`) run every start preset through 30 clock ticks, eight scripted flows and 29 shortcuts, and render all 137 pages in headless Chrome (139 since 5c; 140 since 5e split the Contract board).

Split, the user's calls of 2026-11-21:
- **Track 5:** a screen or flow per document. v0.1.0 builds the design's Today parts, which moves BIOS and game import here from v0.2.0.
- **Track 6:** an interface item per gap, adding the `PS1Console` members its screens need, with core internals left as open calls. The screens are gated on them.

Four interface items were written **split first** (6b here, split on 2026-11-29; 6d, 6g in v0.2.0; 6i in v0.3.0), because the device behind each, the GPU, the CD-ROM drive, every device's state and the SPU, is ROADMAP work with no document yet: each names its sub-documents. Each document carries the design's decisions as `[default: …]` calls and the user's open ones as `[user]`; v0.1.0's were all answered 2026-11-22, its table's documents left with nothing to ask. G13, the PS2 core, waits for v2.x's spike; until then 5h refuses PS2 discs with the reason. Of v0.1.0's other ROADMAP lines, the GPU's and the VRAM comparison's came from 6b's split as track 8 (below); DMA and timers in full and the boot's RAM recorded from SwanStation weren't written at the 2026-11-22 grooming, and each is written with `/istation-backlog-create-item` before v0.1.0's gate is built.

5a shipped on 2026-11-22: the design's tokens, the theme setting and the shared components are in `styles` ([Milestone S](../../assistant/darwin/MILESTONES.md#milestone-s--the-designs-tokens-in-styles)), which opened 5b and 5e. 6a shipped the same day: `PS1Console` boots a PS-EXE, says when the BIOS reached its shell, and in personal builds gives a debug snapshot beside a tracing console ([Milestone T](../../assistant/darwin/MILESTONES.md#milestone-t--the-narrow-interface-boot-the-shell-and-debug-values)), closing G5, G6 and G10. 5b shipped the same day: the Business `session` runs the console off the main actor at 60 frames a second, and the player pauses, resumes, resets and stops it, each with its confirmation ([Milestone U](../../assistant/darwin/MILESTONES.md#milestone-u--the-console-session-and-the-player)), which opened 5c and 5f. 5c shipped the same day: the macOS app opens on Welcome, checks the user's own BIOS until it reaches its shell, keeps it by a bookmark in `library.json` and runs it from the BIOS pane ([Milestone V](../../assistant/darwin/MILESTONES.md#milestone-v--first-run-and-the-bios)), which opened 5d. 5d shipped on 2026-11-23: the macOS app's library keeps games by bookmark in `library.json`, adds files and folders, searches, renames, removes and locates them in a table, a grid and Game info, and plays a PS-EXE through its opening job ([Milestone W](../../assistant/darwin/MILESTONES.md#milestone-w--the-library-of-files)); 5h and 5k no longer wait on it. 5e shipped on 2026-11-28: Settings (⌘,) with its Appearance tab and, in personal builds, its Personal tab; the Acknowledgements window restyled, each notice shown in full; About as the standard panel with the version and routine; the Keyboard Shortcuts sheet (⌘/); and the menu bar, every key from one list in `styles`, the keys of features still to come off until their items ([Milestone X](../../assistant/darwin/MILESTONES.md#milestone-x--settings-the-menus-and-every-shortcut)); 5g, 5j, 5k, 5m and 5n no longer wait on it. 5f shipped the same day: in personal builds the Tools place (⌘7) shows the console's values, its TTY, a trace recorder whose traces `istation-run diff` reads as identical to its own, and a comparison of two traces; the player has a debug drawer (⌥⌘D), Settings › Personal a trace folder, and TraceKit compiles only into personal and tool builds ([Milestone Y](../../assistant/darwin/MILESTONES.md#milestone-y--the-personal-builds-tools-and-debug-drawer)); 5g waits only on 6b.

**Track 8: the GPU, checked against the oracle.** 6b was split on 2026-11-29, the user's call, into three documents built in the order 8a, 8b, 6b, then 5g:
- **8a** ports ProjectPSX's GPU and rasterizer (`Devices/GPU/GPU.cs`, 1,267 lines, of which the timing was already ported).
- **8b** records each frame's VRAM from SwanStation, ProjectPSX and the Swift console, and compares them.
- **6b** keeps the picture member, the VRAM snapshot and the Metal `FrameView`, now gated on 8a.

A probe that day ran the pinned SwanStation core, unmodified, on images built in code. Its core exposes no VRAM by memory id. Its libretro save state (11,534,336 bytes) holds VRAM uncompressed, as 1024 × 512 halfwords at a fixed offset, which a code-built program's known pixels located; 8b records it from there. DMA and timers in full, and the boot's RAM against SwanStation's, join track 8 when they are written. 8a shipped the same day: the GPU's VRAM, GP0's commands and transfers and its software rasterizer, ported from ProjectPSX, drawing about 880 frames a second of textured, shaded quads in `istation-run`'s release build ([Milestone AA](../../assistant/darwin/MILESTONES.md#milestone-aa--the-gpu-and-its-software-rasterizer)), which opened 8b and 6b. 8b shipped the same day: every frame record carries VRAM's checksum from the Swift console, ProjectPSX and SwanStation, whose VRAM is read from its libretro save state at a calibrated offset, and the gate reports VRAM frame by frame. On a program built in code all three agree on every frame; on one that shades, textures, blends and dithers, four differences from SwanStation that psx-spx doesn't settle are listed ([Milestone AB](../../assistant/darwin/MILESTONES.md#milestone-ab--vram-against-swanstation)). 6b shipped the same day: `PS1Console.picture` cuts the display area at each vertical blank, the session carries the latest to the player, personal builds read VRAM through the session, and the player's Metal `FrameView` draws a picture ([Milestone AC](../../assistant/darwin/MILESTONES.md#milestone-ac--the-picture-and-frameview)), closing G1 on the Contract board (32, 5, 14 and 3 once 6b landed) and opening 5g. 5g shipped the same day, the table's last: the macOS player draws the picture per Settings › Video, ⇧⌘S saves it to the app's own Screenshots folder with a toast and Show in Finder, and personal builds gain the Tools pane's VRAM tab ([Milestone AD](../../assistant/darwin/MILESTONES.md#milestone-ad--the-picture-on-screen)). The last two ROADMAP lines without documents were written the same day, the user's call: DMA and timers in full (8c), and the boot matching SwanStation frame by frame (8d). Its one `[user]` call was answered the same day: where psx-spx is silent, the GPU follows SwanStation's recorded behaviour. 8c shipped on 2026-11-30: counters caught up to the cycle of each read and write and counting as psx-spx says, and DMA charging the CPU psx-spx's transfer time, chopping, and DICR's per-block and bus-error bits ([Milestone AE](../../assistant/darwin/MILESTONES.md#milestone-ae--dma-and-timers-in-full)), which opened 8d. 8d shipped the same day, the table's last: the rasterizer's four differences fitted to SwanStation's recorded VRAM, and the boot's timing — fetches, an instruction cache, RAM loads, the vertical blank at Y2, exceptions and interrupts — brought to SwanStation's, so the boot's RAM matches it from frame 0 to about frame 43 on most images, each divergence left listed with its cause ([Milestone AF](../../assistant/darwin/MILESTONES.md#milestone-af--the-boot-against-swanstation)).

| # | Item | Version | File | Status |
|---|---|---|---|---|

### v0.2.0

Tracks 5 and 6 continue (the v0.1.0 preamble tells the story): the library reads discs, discs play, and pads, memory cards and save states arrive, each interface item ahead of its screen. 6d and 6g are split first: the CD-ROM drive (ROADMAP v0.2.0's first line) and every device's saved state get their own documents before building. The GTE, SPU and MDEC line has no document yet. 6e was amended by the controller spike of 2026-11-22 (the v0.3.0 preamble tells it): both ports, the input service's start from notifications, its thresholds, the PS button claimed during play, the handoff to the session (so it waited on 5b, shipped 2026-11-22), focus, and the apps' controller declarations.

| # | Item | Version | File | Status |
|---|---|---|---|---|
| 6c | **The disc readers in a product, and a disc's identity** — gap G2: `DiscKit`, and console and serial from a .cue, .iso or .m3u | v0.2.0 | [interface-disc-readers.md](v0.2.0/interface-disc-readers.md) | 🟢 |
| 5h | **The library reads discs** — console and serial, PS1 and PS2 filters, the scan's results, PS2 refused with the reason | v0.2.0 | [library-reads-discs.md](v0.2.0/library-reads-discs.md) | 🔒 6c |
| 6d | **The narrow interface: discs** — gap G9, split first: the CD-ROM drive, then `insertDisc`, `ejectDisc` and the lid | v0.2.0 | [interface-discs.md](v0.2.0/interface-discs.md) | 🟢 |
| 5i | **Playing discs** — the opening job, reset with the disc, multi-disc games | v0.2.0 | [playing-discs.md](v0.2.0/playing-discs.md) | 🔒 6d, 5h |
| 6e | **The narrow interface: pads** — gap G4: both ports, `setPad`, and GameController input, the PS button claimed during play | v0.2.0 | [interface-pads.md](v0.2.0/interface-pads.md) | 🟢 |
| 5j | **Controllers** — Settings › Controllers, the mapping, the keyboard, the HUD's ports | v0.2.0 | [controllers-settings.md](v0.2.0/controllers-settings.md) | 🔒 6e |
| 6f | **The narrow interface: memory cards** — gap G8: the card device, its bytes in and out, and a reader for its directory | v0.2.0 | [interface-memory-cards.md](v0.2.0/interface-memory-cards.md) | 🔒 6e |
| 5k | **Memory cards** — the pane, its empty state, Move to Trash, and the card policy in Settings | v0.2.0 | [memory-cards-pane.md](v0.2.0/memory-cards-pane.md) | 🔒 6f |
| 6g | **The narrow interface: save states** — gap G7, split first: a versioned format and every device's state | v0.2.0 | [interface-save-states.md](v0.2.0/interface-save-states.md) | 🔒 6d, 6f |
| 5l | **Save states** — eight slots, replace and load confirmed, older formats refused | v0.2.0 | [save-states-sheet.md](v0.2.0/save-states-sheet.md) | 🔒 6g |
| 6h | **The narrow interface: the video standard** — gap G12: PAL or NTSC from GPUSTAT, pacing, and the HUD's target | v0.2.0 | [interface-video-standard.md](v0.2.0/interface-video-standard.md) | 🟢 |

### v0.3.0

Tracks 5 and 6 continue: sound, and the choice of renderer once the Metal renderer exists. 6i is split first: the SPU's port belongs to v0.2.0's "GTE, SPU and MDEC" line. ROADMAP v0.3.0's Metal renderer has no document yet; 6j gains it as a gate when it is written.

**Track 7: the DualShock, from the controller spike.** On 2026-11-22 a spike asked what an external Bluetooth controller needs. A probe app signed ad-hoc with the App Store routine's macOS entitlements ran on macOS 27.0.1 with the user's DualSense in three runs. GameController needed no new entitlement or usage string: the DualSense connected 110 ms after launch as `GCDualSenseGamepad`, battery 0.95, with haptics in each grip. All 14 digital buttons arrived as the right PS1 bit under the design's mapping, and both sticks reported their full range. A snapshot controller built in code made the mapping testable without hardware; one read of all 14 elements took 1.5 µs. The spike numbered ten walls (W1–W10). W1 (no pad in the core) was already 6e's. W2 and W5–W9, and W10's Info.plist half, were written into 6e (v0.2.0), and W10's iOS half into 5o (v0.4.0). The rest became this track: ProjectPSX's only pad is digital (`DigitalController.cs:4`), so the analog pad (W3, 7a) and its rumble (W4, 7b) are iStation's own code from psx-spx, and their settings and port 2's mapping are 7c. The user's calls that day: this track is v0.3.0's, both ports carry a pad, iStation claims the PS button during play, and a game keeps running without input while another app is in front. Each is a dated decision in the documents it shapes, and the rest are `[default: …]`.

| # | Item | Version | File | Status |
|---|---|---|---|---|
| 6i | **The narrow interface: sound** — gap G3, split first: the SPU, `drainAudio`, and AVAudioEngine output | v0.3.0 | [interface-sound.md](v0.3.0/interface-sound.md) | 🟢 |
| 5m | **Sound settings** — Settings › Audio: volume, muting, output | v0.3.0 | [audio-settings.md](v0.3.0/audio-settings.md) | 🔒 6i |
| 6j | **Choosing the renderer** — gap G11: the renderer setting and its picker, after the Metal renderer | v0.3.0 | [interface-renderer-choice.md](v0.3.0/interface-renderer-choice.md) | 🟢 |
| 7a | **The analog pad: the DualShock** — iStation's own from psx-spx: analog mode, the sticks, L3 and R3, the pad type | v0.3.0 | [dualshock-analog-pad.md](v0.3.0/dualshock-analog-pad.md) | 🔒 6e |
| 7b | **Rumble** — the DualShock's two motors, played in a controller's grips through GameController's haptics | v0.3.0 | [dualshock-rumble.md](v0.3.0/dualshock-rumble.md) | 🔒 7a |
| 7c | **Controllers: the pad type, rumble and player 2** — per port: its mapping, Digital or Analog, rumble, the player lights | v0.3.0 | [controllers-pad-type-rumble-and-player-two.md](v0.3.0/controllers-pad-type-rumble-and-player-two.md) | 🔒 7a, 7b, 5j |

### v0.4.0

Track 5 continues on the iPhone: the same view-models, the iPhone's views. Both items sit in [`ios/`](ios/README.md).

| # | Item | Version | File | Status |
|---|---|---|---|---|
| 5n | **The iPhone app: first run, library and settings** — portrait, the Files picker, a large-title list | v0.4.0 | [iphone-library-and-settings.md](ios/v0.4.0/iphone-library-and-settings.md) | 🔒 5h |
| 5o | **The iPhone player** — landscape, the on-screen pad, the pause sheet and save states | v0.4.0 | [iphone-player.md](ios/v0.4.0/iphone-player.md) | 🔒 5n, 6e, 5l |
