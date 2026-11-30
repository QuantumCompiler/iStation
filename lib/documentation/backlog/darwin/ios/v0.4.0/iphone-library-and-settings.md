# IST-5n · The iPhone app: first run, library and settings

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.4.0 |
| **Component** | The iOS app: Presentation `bios`, `library` and `settings`, and the iOS app target |
| **Labels** | `ios`, `presentation`, `library`, `settings` |
| **Epic** | Track 5 · The app's design, a screen or flow per item |
| **Blocked by** | [5h](../../v0.2.0/library-reads-discs.md) |
| **Blocks** | [5o](iphone-player.md) |
| **Reporter** | The design of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

ROADMAP v0.4.0 is the iOS app playing PS1, and today the iOS app is one screen: the player with an Acknowledgements button. This item gives the iPhone, held in portrait, the design's Welcome, library, opening sheet and Settings: the iPhone's views and composition over the Mac app's view-models.

## Description

### User story

**As** someone with an iPhone and their own PS1 BIOS and games, **I want** to choose them through the Files picker, keep them in a large-title library and change Settings in a grouped list, **so that** the iPhone app opens a game the way the Mac app does, recomposed for portrait.

### Background

The design recomposes the Mac app's places for an iPhone held in portrait:
- **Welcome:** Choose BIOS File through the Files picker, with 5c's copy (decided 2026-11-22): for App Store strangers, what a BIOS is, briefly, and one sentence of guidance — it comes from your own console, iStation can't provide one, and it's a 512 KB file — with "iPhone" for "Mac"; the design's `iOS-Welcome` takes the same words in this item's change.
- **Library:** a large-title list with search. Each row has the game's initials, name, console, serial and size; a moved file shows as "Can't find the file", and PS2 discs as "plays in a later version".
- **Toolbar:** Add (+) and Settings (the gear).
- **Opening a game:** a bottom sheet with the job's steps.
- **Settings:** a grouped list (BIOS, controllers, memory cards, display, appearance — 5a's four themes, Match the system first and the default, decided 2026-11-22 — version, Acknowledgements).

The view-models are the Mac app's (5c, 5d, 5h, 5e); this item is the iPhone's views and composition. The item was gated on 5c, 5e and 5h; 5c and 5e have shipped, leaving 5h.

### Evidence

1. Today the iOS app is one screen: the player with an Acknowledgements button (`apps/ios/Sources/iStationApp.swift`).
2. Measured, not guessed, 2026-11-21 (probe): the iOS app carries two acknowledgements, iStation and ProjectPSX.

## Acceptance criteria

- [ ] **Given** the iOS Simulator, **when** Welcome, the BIOS check, the library, the opening sheet and Settings are shown, **then** each matches its iPhone board.
- [ ] **Given** a BIOS and games chosen through Files, **when** the app is relaunched, **then** they stay readable.
- [ ] `swift test`, the strict build and both iOS routines' builds pass.

## Constraints

- **Shared view-models.** View-models are shared and import no UI toolkit; only views differ by platform ([ADR 0023](../../../../adrs/darwin/presentation-is-mvvm-and-styles-carries-the-design.md)).
- **Interpreter only.** The iOS App Store app generates no code at run time: interpreter only (SPEC, Apple constraints).
- **Touch and type.** Touch targets at least 44 points; text follows Dynamic Type (the iOS type ramp in `tokens.json`).
- **Security-scoped files.** Files chosen through the Files picker are read only, through security-scoped bookmarks.

## Technical approach

| File | Change |
|---|---|
| Presentation `bios`, `library` and `settings` | iPhone views (`#if os(iOS)`) over the same view-models, with previews per state. |
| The iOS app target | `NavigationStack` with the library as its root, `.fileImporter`, `.sheet` for Settings, Acknowledgements and the opening job. |

Tests: the view-models' tests already cover behavior; the iPhone adds previews per state and an iOS build in CI's pipeline.

**Reference.** The design: boards `iOS-Welcome`, `iOS-Library`, `iOS-Opening` and `iOS-Settings`; contract rows C01, C11, C13, C14 and C37–C39; the iOS type ramp and sizes in `tokens.json`. In-house: today's `RootView` in the iOS app.

## Testing

- **Previews.** A preview per board's state.
- **The shared view-models' tests.** They already cover behavior.
- **The iOS App Store archive.** It still builds clean.

## Open questions

| Question | Status | Answer |
|---|---|---|
| How does the iPhone library play a game, and where is Game info? | `[default]` | The iPhone library plays a game on a tap, and Game info is a swipe action's sheet. The design shows tap to play. |
| What does a memory card's delete say on the iPhone? | `[default]` | On the iPhone a memory card's delete says it can't be undone, since there is no Trash. |
| Is contract row C11's bookmark probe repeated on iOS? | `[default]` | Contract row C11's bookmark probe is repeated on iOS under its App Store routine. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |
| 2026-11-22 | Welcome takes 5c's copy, with "iPhone" for "Mac"; the design's `iOS-Welcome` takes the same words in this item's change. | — |
| 2026-11-22 | Appearance offers 5a's four themes, Match the system first and the default. | — |

## Out of scope

- The player: it is 5o's.
- The Mac app: this item is iOS only.

## Links

- **Blocked by:** [5h · The library reads discs](../../v0.2.0/library-reads-discs.md) · **Blocks:** [5o · The iPhone player](iphone-player.md) · **Relates to:** 5c, 5d, 5e (the Mac app's view-models, shipped), [ADR 0023](../../../../adrs/darwin/presentation-is-mvvm-and-styles-carries-the-design.md)
