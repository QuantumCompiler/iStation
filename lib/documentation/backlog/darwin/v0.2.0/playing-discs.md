# IST-5i · Playing discs

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.2.0 |
| **Component** | Business `session` and Presentation `library` and `player` (the opening job, Reset, Change Disc) |
| **Labels** | `discs`, `opening-job`, `multi-disc` |
| **Epic** | Track 5 · The app's design, a screen or flow per item |
| **Blocked by** | [6d](interface-discs.md), [5h](library-reads-discs.md) |
| **Blocks** | — |
| **Reporter** | The design of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

With discs crossing the interface (6d), Play works for discs: the opening job reads the disc and powers on with it, Reset inserts the disc again, and multi-disc games offer the next disc. In the library, PS1 discs play; PS2 discs keep their refusal (5h).

## Description

### User story

**As** a player, **I want** to press Play on a PS1 disc in my library and have it open, boot and run, with Reset and a disc change for multi-disc games, **so that** I can play my own discs in the macOS app.

### Background

With discs crossing the interface (6d), Play works for discs:
- **The opening job:** open the file through its bookmark, read its SYSTEM.CNF, power on with the BIOS, insert the disc ("Disc 1 of 3" for a playlist), then the player. Cancel (⌘.) stops it.
- **Reset:** inserts the disc again after powering on, and its alert's Details names both calls.
- **Multi-disc games:** offer the next disc.
- **The library:** "Discs play from v0.2.0." goes away for PS1 discs; PS2 discs keep their refusal (5h).

### Evidence

1. **The design shows no swap control:** it shows the opening job's "Disc 1 of 3" but no control to change the disc, so the Change Disc board is added in the design in the same change (the design's CLAUDE.md).

## Acceptance criteria

- [ ] **Given** a PS1 disc in the library, **when** the user plays it, **then** it plays through the opening job, matching `Mac-PlayerOpening` then `Mac-PlayerRunning`.
- [ ] **Given** a multi-disc game, **when** the user resets or changes the disc, **then** Reset and disc change work; the Change Disc board is in the design.
- [ ] **Given** a PS1 game the user owns, **when** it is played in the macOS app, **then** it boots (v0.2.0's gate: the user's run).
- [ ] `swift test` and the strict build pass.

## Constraints

- **The user's files are read only.** They are read through their bookmarks, never copied.
- **No UI toolkit in view-models.** View-models import no UI toolkit; the job draws through `JobSheet` (5a).
- **No real game in tests.** Discs are in-memory fakes behind the session protocol.

## Technical approach

| File | Change |
|---|---|
| Business `session` | Power on and insert (6d), each step reported for the job, and disc swap for a playlist. |
| Presentation `library` and `player` | Play for discs, the opening job, the Reset alert's Details, and a disc-change command in the Game menu for multi-disc games. |
| `tests/business/session/` | The steps, cancel, swap. |
| `tests/presentation/library/` | Play enabled for PS1 discs, refused for PS2 and missing files. |

`session` is 5b's Business module (decided 2026-11-22), importing only the standard library and Swift concurrency, its Core constraint. Opening the file through its bookmark and identifying it (6c's `DiscIdentity.read(url:)`) are an opener the macOS app target supplies, reported as the job's first two steps.

**Reference.** The design: boards `Mac-PlayerOpening`, `Mac-ResetConfirm`, `Mac-PlayerRunning`; contract rows C06, C12 and C30; the scripted flow "play" in `tools/check.mjs`.

## Testing

No real game: discs are in-memory fakes behind the session protocol.

- **Session tests over in-memory discs.** Each step in order, cancel at each step leaves no console running, a swap reaches the console.
- **View-model tests.** Play's enabled state per game.
- **Gate:** `swift test` and the strict build.

## Open questions

| Question | Status | Answer |
|---|---|---|
| How a multi-disc game changes disc: the design shows the opening job's "Disc 1 of 3" but no swap control, so its board is added in the design in the same change (the design's CLAUDE.md) | `[default]` | Game › Change Disc lists an .m3u's discs, the current one checked. |
| Which disc Reset inserts | `[default]` | Reset re-inserts the disc that was in the drive. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |

## Out of scope

- Playing PS2 discs: they keep 5h's refusal.

## Links

- **Blocked by:** [6d](interface-discs.md), [5h](library-reads-discs.md) · **Blocks:** — · **Relates to:** [6c](interface-disc-readers.md) (`DiscIdentity.read(url:)`), 5a (`JobSheet`), 5b (`session`)
