# IST-5h · The library reads discs

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.2.0 |
| **Component** | Data and Presentation `library` |
| **Labels** | `library`, `discs`, `scan`, `ps2-refusal` |
| **Epic** | Track 5 · The app's design, a screen or flow per item |
| **Blocked by** | [IST-6c](interface-disc-readers.md) |
| **Blocks** | [IST-5i](playing-discs.md), [IST-5n](../ios/v0.4.0/iphone-library-and-settings.md) |
| **Reporter** | The design of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

With the disc readers linked (6c), the library becomes the design's full one: each disc's console and serial from its SYSTEM.CNF, a format detail, PS1 and PS2 filters, a scan step that reads each disc with a result per file, and PS2 discs listed but refused at Play with the reason.

## Description

### User story

**As** a player with a library of disc images, **I want** the library to read each disc's console and serial, filter by PS1 and PS2, and tell me per file what the scan did, **so that** I see what each game is and why one cannot be added or played.

### Background

The design's full library, once the readers are linked (6c):
- **Console and Serial columns:** filled from each disc's SYSTEM.CNF, in place of "Unknown".
- **Format column:** ".cue · 2 tracks", ".m3u · 3 discs".
- **Sidebar:** PS1 (⌘2) and PS2 (⌘3) filters.
- **The scan job:** a "Read each disc" step, with a result per file. Added files say console and serial. Skipped ones say "Already in your library". Failed ones say why in plain words, with the backend's case beside them (`SystemCNF → nil`, `DiscError.truncated`, `DiscError.unreadable`).
- **PS2 discs:** listed with a "Plays later" chip and refused at Play with the reason, quoting `SystemCNF(text:) → console: .ps2`.

The item was originally gated on 6c and 5d; 5d (the library of files) shipped on 2026-11-23 ([Milestone W](../../../assistant/darwin/MILESTONES.md#milestone-w--the-library-of-files)), so it waits only on 6c.

## Acceptance criteria

- [ ] **Given** the design's boards, **when** the library, inspector, filters, scan results and PS2 refusal are shown, **then** they match their boards.
- [ ] **Given** a library saved by v0.1.0, **when** it loads and the user runs Scan Again, **then** it loads, and Scan Again fills in its discs' consoles and serials.
- [ ] `swift test` and the strict build pass.

## Constraints

- **No game files.** No disc image or game in the repository: fixtures in memory.
- **The library stays readable.** `library.json` gains console and serial as defaulted fields; a library written by v0.1.0 keeps loading, from its recorded fixture ([ADR 0026](../../../adrs/darwin/two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md) §5).
- **No UI toolkit in view-models.** View-models import no UI toolkit.

## Technical approach

| File | Change |
|---|---|
| Data `library` | Console, serial, format detail, read when a game is added and again on Scan Again. |
| Presentation `library` | The columns and filters, the scan's read step and results, the PS2 refusal through `DetailsAlert`. |
| `tests/presentation/library/` | Tests over a fake identity service (each outcome). |
| `tests/data/library/` | The v0.1.0 fixture still decodes. |

**Reference.** The design: boards `Mac-Library`, `Mac-LibraryInspector`, `Mac-LibraryPs2`, `Mac-Ps2Refused`, `Mac-ScanRunning`, `Mac-ScanStopped` and `Mac-ScanDone`; contract rows C14–C17, C35, C36 and C53; the scripted flows "add a folder" and "refusals" in `tools/check.mjs`.

## Testing

- **View-model tests.** Each scan outcome and the PS2 refusal.
- **The store's fixture test.** Across the version step: the v0.1.0 fixture still decodes.

## Open questions

| Question | Status | Answer |
|---|---|---|
| PS2 discs before v2.x: list them and refuse them with the reason (designed), or hide them until PS2 plays? | `[user]` | — |
| Is a disc that fails to read added? | `[default]` | A disc that fails to read is not added, and its result says why. Adding it would put an unplayable row in the library. |
| What happens to a disc v0.1.0 listed unread that now fails to read? | `[default]` | A disc v0.1.0 listed unread (5d's decision of 2026-11-22, [Milestone W](../../../assistant/darwin/MILESTONES.md#milestone-w--the-library-of-files)) that now fails to read stays listed, Console and Serial "Unknown", Play off with the reason in plain words and the backend's case beside it; Scan Again re-reads such entries without duplicating them and never removes one. Removing what the user added would surprise them; only Remove from Library… removes. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |
| 2026-11-23 | 5d shipped ([Milestone W](../../../assistant/darwin/MILESTONES.md#milestone-w--the-library-of-files)), leaving 6c as the only gate. | — |

## Out of scope

- Playing a disc is 5i's.

## Links

- **Blocked by:** [IST-6c](interface-disc-readers.md) · **Blocks:** [IST-5i](playing-discs.md), [IST-5n](../ios/v0.4.0/iphone-library-and-settings.md) · **Follows from:** 5d ([Milestone W](../../../assistant/darwin/MILESTONES.md#milestone-w--the-library-of-files))
