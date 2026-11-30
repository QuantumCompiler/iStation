# IST-5o · The iPhone player

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.4.0 |
| **Component** | Presentation `player` and `savestates` on iOS; the iOS app target |
| **Labels** | `ios`, `player`, `on-screen-pad`, `controllers` |
| **Epic** | Track 5 · The app's design, a screen or flow per item |
| **Blocked by** | [5n](iphone-library-and-settings.md), [6e](../../v0.2.0/interface-pads.md), [5l](../../v0.2.0/save-states-sheet.md) |
| **Blocks** | — |
| **Reporter** | The design of 2026-11-21; the controller spike of 2026-11-22 (wall W10's iOS half) |
| **Created** | 2026-11-21 |

---

## Summary

The iOS app has no iPhone player of the design's shape. This item builds it: the phone turned to landscape with the picture filling the screen, an on-screen pad that feeds the same input the controllers do (6e) and hides when a controller connects, a pause button opening a bottom sheet, and the Mac's eight save-state slots in a bottom sheet. iOS only.

## Description

### User story

**As** someone playing a PS1 game on an iPhone, **I want** a landscape player with an on-screen pad, a pause sheet and save states, and a Bluetooth controller that just takes over, **so that** a game plays on the phone with or without a controller and no press reaches a control under the player.

### Background

The design's iPhone player turns the phone to landscape and fills the screen:
- **The picture:** fitted to the height, 520 × 390 on a 844 × 390 screen.
- **The on-screen pad:** the direction pad on the left; four face buttons drawn as plain outlines in one color, each named in words for VoiceOver; L1, L2, R1 and R2 in the corners; Select and Start below.
- **Pause:** a button at the top centre that opens a bottom sheet with Resume, Save State, Load State, Reset… and Quit Game…. Reset… and Quit Game… are 5b's Reset and Stop (decided 2026-11-22): each asks first with its Details as on the Mac, and Quit Game… saves nothing by itself, offering Save First… once save states exist (5l).
- **Save and Load State:** the same eight slots as the Mac, in a bottom sheet.

The on-screen pad feeds the same input the controllers do (6e); a connected controller hides it.

6e claims the PS button during play (the user's call, 2026-11-22); on the iPhone, where there is no keyboard, its press opening the pause sheet is the most useful thing it could do, if the press reaches the app (6e's open call).

### Evidence

1. **W10 — a controller on the iPhone** (the controller spike, 2026-11-22, from the iOS 27.2 SDK's headers; nothing was run on a device). On iOS a controller's presses can also reach the app's views and gesture recognizers unless a view claims them with `GCEventInteraction` (iOS 18 and later; its `receivesEventsInView`, iOS 26 and later, keeps both): without it, Cross could also press a focused SwiftUI control under the player.
2. **The app's target is iOS 17**, so the interaction is added behind `#available`.

## Acceptance criteria

- [ ] **Given** the iOS Simulator, **when** the player, the pause sheet and the save-state sheet are shown, **then** they match their iPhone boards.
- [ ] **Given** an iPhone or iPad, **when** a PS1 game is played with the on-screen pad, **then** it plays (v0.4.0's gate: the user's run).
- [ ] **Given** a Bluetooth controller connected, **when** a game is played, **then** the on-screen pad hides, the game plays, and no press reaches a control under the player (the user's run on a device).
- [ ] `swift test`, the strict build and both iOS routines' builds pass.

## Constraints

- **No Sony marks.** No logo and no colored shapes; the face buttons are outlines, named in words.
- **Shared view-models.** View-models are shared with the Mac (5b, 5l); only views differ.
- **Interpreter only on iOS.** Nothing generates code at run time.
- **Touch targets.** At least 44 points.

## Technical approach

| File | Change |
|---|---|
| Presentation `player` | An iPhone `PlayerView` (`#if os(iOS)`): `FrameView` (6b) in a `UIViewRepresentable`, with a `GCEventInteraction` (`handledEventTypes = .gamepad`) on it behind `#available(iOS 18, *)`; the on-screen pad as SwiftUI buttons feeding the input service; the pause sheet with `.presentationDetents` |
| Presentation `savestates` (5l) | The bottom-sheet presentation |
| The iOS app target | `.fullScreenCover` for the player, landscape only |
| Tests | The shared view-models' tests; previews per state; a test that the on-screen pad produces the same `PS1PadButtons` as the mapped controller |

**Reference.** The design: boards `iOS-Player`, `iOS-Pause` and `iOS-States`; contract rows C21, C28 and C31; the iOS sizes in `tokens.json`. Apple's SDK: `GCEventInteraction.h` (iOS 27.2).

## Testing

- **The pad test.** The on-screen pad produces the same `PS1PadButtons` as the mapped controller.
- **Previews.** A preview per board's state.
- **The pad's visibility.** A test that the pad's visibility follows the input service's connect and disconnect.

## Open questions

| Question | Status | Answer |
|---|---|---|
| The on-screen face buttons: plain outline shapes (designed), or words only, until the trademark check before v1.0.0? | `[user]` | — |
| SwiftUI buttons for the pad, or GameController's virtual controller? | `[default]` | SwiftUI buttons for the pad rather than GameController's virtual controller. The virtual controller labels its buttons A, B, X and Y, which don't match the PS1's. |
| The pad's opacity and visibility | `[default]` | The pad's opacity is a setting, 85% by default, and hides while a controller is connected. |
| On iOS 17, without `GCEventInteraction`, how does a controller's press stay out of the views? | `[default]` | On iOS 17, without `GCEventInteraction`, the player takes no SwiftUI focus while a controller is connected, so a press reaches nothing under it. |
| What does the PS button do on the iPhone? | `[default]` | The PS button opens the pause sheet when its press reaches the app (6e's live check); otherwise the pause button is the only way in. |
| A controller connecting and disconnecting | `(consumed decision)` | 6e's input service, which starts from `GCControllerDidConnect` (6e, W5); hiding the pad follows it. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |
| 2026-11-22 | Reset… and Quit Game… are 5b's Reset and Stop: each asks first with its Details as on the Mac, and Quit Game… saves nothing by itself, offering Save First… once save states exist (5l). | — |
| 2026-11-22 | iStation claims the PS button while a game runs (6e builds it). | the user |

## Out of scope

- The macOS app: this item is iOS only.

## Links

- **Blocked by:** [5n](iphone-library-and-settings.md) · [6e](../../v0.2.0/interface-pads.md) · [5l](../../v0.2.0/save-states-sheet.md) · **Relates to:** 5g (shipped: [Milestone AD](../../../../assistant/darwin/MILESTONES.md#milestone-ad--the-picture-on-screen)) · 5b · 6b
