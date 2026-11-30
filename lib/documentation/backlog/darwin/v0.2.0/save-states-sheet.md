# IST-5l · Save states

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.2.0 |
| **Component** | Presentation `savestates` (new place), with `player` and `library` |
| **Labels** | `save-states`, `player`, `confirmations` |
| **Epic** | Track 5 · The app's design, a screen or flow per item |
| **Blocked by** | [6g](interface-save-states.md) |
| **Blocks** | [5o](../ios/v0.4.0/iphone-player.md) |
| **Reporter** | The design of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

Once save states cross the interface (6g), the app gains Save State… (⌘S) and Load State… (⌘L): a sheet of eight slots per game, with replacing and loading confirmed, older formats refused with both named, Save First… on Stop's alert, and a save count in Game info.

## Description

### User story

**As** a player, **I want** to save my game into one of eight slots and load it back later, confirmed before anything is replaced, **so that** I can resume a game where I was, even after quitting and relaunching the app.

### Background

With save states crossing the interface (6g), the design adds:
- **Save State… (⌘S) and Load State… (⌘L):** a sheet of eight slots per game, each with its picture, when it was saved, the frame and the format.
- **Confirmations:** replacing a filled slot confirms ("can't be undone"), with `saveState()` under Details. Loading confirms that what's happening now is replaced.
- **Older formats:** a save in an older format is refused with both formats named, never loaded.
- **Stopping:** Stop's alert gains Save First….
- **Game info:** shows how many saves a game has.

## Acceptance criteria

- [ ] **Given** a game playing, **when** ⌘S and ⌘L open the save and load sheets, and the replace and load confirmations and the older-format refusal are shown, **then** each matches its board.
- [ ] **Given** a state saved, **when** the app is quit and relaunched and the state loaded, **then** the game resumes where it was.
- [ ] `swift test` and the strict build pass.

## Constraints

- **A save state carries its version.** An older one is refused with a message ([ADR 0026](../../../adrs/darwin/two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md) §5).
- **No UI toolkit in view-models.** View-models import no UI toolkit; slot files are an injected store.
- **Nothing saved unasked.** Nothing is saved without the person asking: no automatic save on Stop.

## Technical approach

| File | Change |
|---|---|
| Presentation, new place `savestates` | The sheet's view-model over the session (5b) and a slot store, with views and previews per state. |
| Presentation `player` | The toolbar and Game menu commands; Stop's Save First…. |
| Presentation `library` | Game info's save-state count. |
| `…/Application Support/iStation/Save States/<serial>/slot-<n>.state` | The app side: each slot file, with a thumbnail made from the latest picture's raw 15- or 24-bit rows (6b) by 5g's shared converter in `styles`, since the core hands no RGBA and Metal converts only what is on screen (decided 2026-11-22). |
| `tests/presentation/savestates/` | First empty slot chosen, replace confirming, load confirming, older format refused. |

**Reference.** The design: boards `Mac-StatesSave`, `Mac-StatesOverwrite`, `Mac-StatesLoad`, `Mac-StatesVersionError` and `Mac-StopConfirm`; contract rows C31 and C32; the `Processes` board's file table; the scripted flow "play" in `tools/check.mjs`, which saves, replaces and refuses an older save.

## Testing

- **View-model tests.** Each state, over a fake session and store.
- **Previews.** A preview per board's state.
- **Gate:** `swift test` and the strict build.

## Open questions

| Question | Status | Answer |
|---|---|---|
| How many slots, and what keys them | `[default]` | Eight slots per game, keyed by the disc's serial. The design's decision; a PS-EXE with no serial keys by its file's SHA-1, worked out as 5c fingerprints the BIOS and kept in `library.json` (5d) as a defaulted field. |
| Whether Stop saves | `[default]` | No automatic save on Stop; Stop asks, and offers Save First…. The design's decision. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |
| 2026-11-22 | Slot thumbnails are made from the latest picture's raw 15- or 24-bit rows (6b) by 5g's shared converter in `styles`, since the core hands no RGBA and Metal converts only what is on screen. | — |
| 2026-11-29 | 5g shipped ([Milestone AD](../../../assistant/darwin/MILESTONES.md#milestone-ad--the-picture-on-screen)), leaving 6g as the only gate. | — |

## Links

- **Blocked by:** [6g](interface-save-states.md) · **Blocks:** [5o](../ios/v0.4.0/iphone-player.md) · **Follows from:** 5b (the session), 6b (the picture), 5g (shipped, [Milestone AD](../../../assistant/darwin/MILESTONES.md#milestone-ad--the-picture-on-screen))
