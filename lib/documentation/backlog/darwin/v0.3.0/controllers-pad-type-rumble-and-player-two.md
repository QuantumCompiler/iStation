# IST-7c · Controllers: the pad type, rumble and player 2

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.3.0 |
| **Component** | Presentation `settings` (the Controllers tab) and `player` (the HUD's ports line), with 6e's input service |
| **Labels** | `settings`, `controllers`, `rumble`, `player-two` |
| **Epic** | Track 7 · The DualShock, from the controller spike |
| **Blocked by** | [7a](dualshock-analog-pad.md), [7b](dualshock-rumble.md), [5j](../v0.2.0/controllers-settings.md) |
| **Blocks** | — |
| **Reporter** | The controller spike of 2026-11-22 |
| **Created** | 2026-11-22 |

---

## Summary

5j builds Settings › Controllers for one player on a digital pad, and the controller spike added a second port (6e), an analog pad (7a) and rumble (7b) that nothing lets a person choose. This item adds, per port, its own mapping, the pad type, rumble, the analog pad's extra elements in the mapping, and the player number on the controller.

## Description

### User story

**As** a player, **I want** to set each port's mapping, choose Digital or Analog (DualShock), turn rumble on or off and see my port on the controller's player lights, **so that** a second controller can play on port 2 and analog games and rumble work the way I choose.

### Background

5j builds Settings › Controllers for one player on a digital pad: connected controllers with a port picker, port 1's mapping, the keyboard, the HUD's ports line. The controller spike (2026-11-22) added a second port (6e), an analog pad (7a) and rumble (7b), and nothing lets a person choose them. This item adds, per port:
- **Its own mapping**: port 2 gets the table port 1 has, with Restore Defaults.
- **The pad type**: Digital or Analog (DualShock), contract row C54, which today shows "Digital pad".
- **Rumble**: on or off, shown for an analog pad on a controller that reports haptics.
- **The analog pad's extra elements**: L3, R3 and the Analog button in the mapping.
- **The player number on the controller**: `GCController.playerIndex` set to the controller's port, so a DualSense's player lights show 1 or 2.

### Evidence

1. **The spike's evidence (2026-11-22):** the DualSense reported a light, haptics with left and right grips, and a battery; [7a](dualshock-analog-pad.md), [7b](dualshock-rumble.md) and [6e](../v0.2.0/interface-pads.md) carry the measurements.
2. **Contract row C54** today shows "Digital pad".

## Acceptance criteria

- [ ] **Given** Settings › Controllers, **when** a person sets or restores each port's mapping, pad type and rumble, **then** each is set or restored, matching the new boards.
- [ ] **Given** a DualSense on a port, **when** it connects, **then** its player lights show its port.
- [ ] **Given** a game running, **when** the HUD is shown, **then** it names each port's device and pad type.
- [ ] `swift test` and the strict build pass.

## Constraints

- **No UI toolkit in view-models.** View-models import no UI toolkit: GameController reaches them through 6e's injected input service, with fakes in previews and tests.
- **Settings persist with defaults.** An install from before this item keeps loading: port 2's mapping, the pad type (digital) and rumble (on) decode with their defaults.
- **No Sony marks.** Buttons in words, no logo or coloured shapes.

## Technical approach

| File | Change |
|---|---|
| Presentation `settings` | 5j's Controllers tab and its view-model gain the per-port rows above. |
| Presentation `player` | The HUD's ports line names the pad type ("Port 1: Wireless Controller · Analog"). |
| The input service (6e) | `playerIndex` set per port; the pad type and rumble setting passed to the session and the console (7a, 7b). |
| `lib/documentation/design/darwin/` | The canvas has no boards for these states, so they're added first, on the canvas, and mirrored here with its tools (`mirror.mjs`, then `check.mjs`). |
| `tests/presentation/settings/` | Port 2's mapping, the pad type, rumble's row shown and hidden, the defaults an older settings file decodes to. |

**Reference.** The design: `Mac-SettingsControllers`, `Mac-SettingsNoControllers` and `Mac-PlayerRunning`; contract rows C27–C29 and C54. [5j's document](../v0.2.0/controllers-settings.md), which this extends. The spike's evidence: the DualSense reported a light, haptics with left and right grips, and a battery ([7a](dualshock-analog-pad.md), [7b](dualshock-rumble.md) and [6e](../v0.2.0/interface-pads.md) carry the measurements).

## Testing

- **View-model tests.** Every new state, over a fake input service.
- **Previews.** A preview per state, matching its new board.
- **Settings decoding.** A settings file from before this item decodes to the defaults above.
- **Gate:** `swift test` and the strict build.

## Open questions

| Question | Status | Answer |
|---|---|---|
| A new port's pad type and rumble | `[default]` | A new port's pad type is Digital, and rumble is on. The safe choice for games that know nothing of analog ([7a](dualshock-analog-pad.md)'s default). |
| Port 2's default mapping | `[default]` | Port 2's default mapping is port 1's for controllers; for the keyboard, port 2 has no default keys and is mapped by hand. |
| The iPhone's settings | `[default]` | The iPhone's settings (5n's Controllers row) use the same view-model, built with 5n. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-22 | Both ports carry a pad, and a second controller plays on port 2. | the user |
| 2026-11-22 | The analog pad, rumble and their settings are v0.3.0's, track 7. | the user |

## Out of scope

- A dead-zone setting ([7a](dualshock-analog-pad.md)'s default leaves it for later).
- The iPhone's views ([5n](../ios/v0.4.0/iphone-library-and-settings.md), v0.4.0).

## Links

- **Blocked by:** [7a](dualshock-analog-pad.md), [7b](dualshock-rumble.md), [5j](../v0.2.0/controllers-settings.md) · **Blocks:** — · **Relates to:** [6e](../v0.2.0/interface-pads.md), [5n](../ios/v0.4.0/iphone-library-and-settings.md)
