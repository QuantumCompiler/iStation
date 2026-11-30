# IST-5j · Controllers

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.2.0 |
| **Component** | Presentation `settings` (the Controllers tab) and `player` (the HUD's ports line) |
| **Labels** | `settings`, `controllers`, `input-mapping` |
| **Epic** | Track 5 · The app's design, a screen or flow per item |
| **Blocked by** | [6e](interface-pads.md) |
| **Blocks** | [7c](../v0.3.0/controllers-pad-type-rumble-and-player-two.md) |
| **Reporter** | The design of 2026-11-21 |
| **Created** | 2026-11-21 |

---

## Summary

Once pads cross the interface (6e), Settings gains a Controllers tab: the connected controllers with their batteries and port pickers, port 1's mapping against controller elements and keyboard keys with Restore Defaults, and the keyboard playing on port 1 when no controller is connected. The player's HUD says what is on each port.

## Description

### User story

**As** a player, **I want** to see my connected controllers, choose their ports and remap port 1's buttons to controller elements and keyboard keys, **so that** I can play with a controller or the keyboard and see in the HUD which device is on each port.

### Background

With pads crossing the interface (6e), the design adds a Controllers tab to Settings:
- **Connected controllers:** each with its battery where it reports one, and a port picker.
- **Port 1's mapping:** 14 console buttons, each against a controller element and a keyboard key, with Restore Defaults.
- **No controller:** the keyboard plays on port 1.
- **The player's HUD:** says what is on each port ("Port 1: Wireless Controller · Port 2: Keyboard").

Pad buttons are named in words (Cross, Circle, Square, Triangle), never drawn as shapes on the Mac.

### Evidence

1. **The design's default keys:** arrows for the direction pad, X Cross, C Circle, Z Square, S Triangle, Q L1, E R1, 1 L2, 3 R2, Space Select, Return Start.
2. **Contract row C27 is tagged verify:** a controller's battery reporting varies by controller.

## Acceptance criteria

- [ ] **Given** Settings › Controllers, **when** it is shown with and without a controller, **then** it matches `Mac-SettingsControllers` and `Mac-SettingsNoControllers`; remapping and Restore Defaults work.
- [ ] **Given** a connected controller and the keyboard, **when** a game runs, **then** both play, and the HUD names each port's device.
- [ ] `swift test` and the strict build pass.

## Constraints

- **No UI toolkit in view-models.** View-models import no UI toolkit: GameController state reaches them through an injected input service, with fakes in previews and tests.
- **Settings persist with defaults.** Settings persist with defaults, so an older install keeps loading.
- **No Sony marks.** Buttons in words, no logo or colored shapes.

## Technical approach

| File | Change |
|---|---|
| Presentation `settings` | The Controllers tab and its view-model over the input service (6e). |
| Presentation `player` | The HUD's ports line. |
| `tests/presentation/settings/` | Connect, disconnect, port change, restore defaults, the no-controller state. |

**Reference.** The design: boards `Mac-SettingsControllers`, `Mac-SettingsNoControllers` and `Mac-PlayerRunning` (the HUD); contract rows C27–C29 and C54. Its default keys: arrows for the direction pad, X Cross, C Circle, Z Square, S Triangle, Q L1, E R1, 1 L2, 3 R2, Space Select, Return Start.

## Testing

- **View-model tests.** Every state, over a fake input service.
- **Previews.** A preview per state, matching its board.
- **Gate:** `swift test` and the strict build.

## Open questions

| Question | Status | Answer |
|---|---|---|
| Port 1's default keys and element mapping | `[default]` | The design's default keys and element mapping, as above. |
| When a controller's battery shows | `[default]` | A controller's battery shows only when GameController reports one. Contract row C27 is tagged verify: reporting varies by controller. |
| Which keys reach the game | `[default]` | ⌘ shortcuts never reach the game; plain keys do while the player has focus. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |

## Links

- **Blocked by:** [6e](interface-pads.md) · **Blocks:** [7c](../v0.3.0/controllers-pad-type-rumble-and-player-two.md) · **Follows from:** 5e, its other gate when written, now shipped ([Milestone X](../../../assistant/darwin/MILESTONES.md#milestone-x--settings-the-menus-and-every-shortcut))
