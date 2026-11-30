# IST-7a · The analog pad: the DualShock

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.3.0 |
| **Component** | Business `ps1` (the analog pad), `PS1Console`, and 6e's input service |
| **Labels** | `controllers`, `analog-pad`, `own-code` |
| **Epic** | Track 7 · The DualShock, from the controller spike |
| **Blocked by** | [6e](../v0.2.0/interface-pads.md) |
| **Blocks** | [7b](dualshock-rumble.md), [7c](controllers-pad-type-rumble-and-player-two.md) |
| **Reporter** | The controller spike of 2026-11-22 (wall W3) |
| **Created** | 2026-11-22 |

---

## Summary

The console has no analog pad, so games that need a DualShock can't be played and a modern controller's sticks go unused. This item adds the DualShock as iStation's own code from psx-spx: analog mode, the sticks, L3 and R3, and the pad type, with a controller's sticks and stick clicks mapped to it.

## Description

### User story

**As** a player with a modern controller, **I want** each port to carry a DualShock whose sticks and stick clicks follow my controller's, **so that** games that need a DualShock can be played and my controller's sticks are no longer unused.

### Background

This is wall W3 of the controller spike (2026-11-22). 6e ports ProjectPSX's digital pad and leaves "the pad type (digital, analog) and sticks" for later; the design's contract row C54, "Digital or analog pad", shows "Digital pad" until the core has a pad type, and gap G4's note names the same later member. This item is that later.

ProjectPSX has no analog pad to port, so the DualShock is iStation's own code, written from psx-spx's controllers chapter, beside 6e's ported digital pad. A PS2's DualShock 2 (pressure-sensitive buttons) belongs to v2.x and Play!.

### Evidence

1. **ProjectPSX's only pad is the digital one:** its type is 0x5A41 (`ProjectPSX/Devices/Input/DigitalController.cs:4`), it answers only the poll (`0x01`, then `0x42`), and it has no analog mode, no configuration commands and no sticks.
2. **Both sticks report their full range.** Measured, not guessed (2026-11-22, the spike's second live run: the user's DualSense over Bluetooth, under the App Store routine's sandbox): the left stick from x −1.00 to 1.00 and y −1.00 to 1.00, the right to x 1.00.
3. **Both stick clicks arrive.** The same run: `Left Thumbstick Button` and `Right Thumbstick Button` arrived, which on a DualShock are L3 and R3.
4. **GameController's y axis is positive up.** The same run: the direction pad read y = 1 for up, and the sticks the same, so the pad's stick bytes, which psx-spx gives as 00h for up and left, are inverted on y.

## Acceptance criteria

- [ ] **Given** either port, **when** it is given an analog pad, **then** it carries one, and its protocol passes the tests under Testing.
- [ ] **Given** a connected controller, **when** its sticks and stick clicks move, **then** they reach the console as a DualShock's.
- [ ] **Given** a game that needs a DualShock, **when** it runs, **then** it reads the analog pad (the user's run, with their own game).
- [ ] `swift test` and the strict build pass.

## Constraints

- **The clean room.** ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)) ProjectPSX has no analog pad to port, so the DualShock is **iStation's own code, written from psx-spx's controllers chapter**, beside 6e's ported digital pad. Its file carries iStation's MIT header and no provenance line ([ADR 0014](../../../adrs/darwin/own-code-is-mit-and-derived-code-keeps-its-notice.md)); never from a GPL emulator's source.
- **Business imports no Apple framework.** The core takes stick bytes, and the mapping from GameController's floats lives above it, with 6e's input service.
- **The interface stays narrow.** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md)) One pad state per port per frame.
- **Recorded comparisons keep both ports empty.** As 6e's do (`tools/projectpsx-trace/README.md`).

## Technical approach

| File | Change |
|---|---|
| Business, `ps1` | An analog pad beside 6e's digital pad, under the same `Controller` shape ProjectPSX uses. |
| `PS1Console` | `setPad(port: Int, state: PS1PadState)` beside 6e's `setPad(port:buttons:)`, with `PS1PadState` the buttons plus both sticks' bytes; `setPadType(port: Int, _ type: PS1PadType)` (`.digital`, `.analog`), contract row C54. |
| 6e's input service and the session | Both sticks and both stick clicks mapped to `PS1PadState` (floats to bytes, y inverted). |
| `tests/business/ps1/` | Programs built in code drive the protocol; the mapping's tests run over snapshot controllers. |

The analog pad's protocol, from psx-spx:
- **The ID byte:** 41h in digital mode, 73h in analog mode, F3h in configuration mode.
- **The stick bytes:** four after the two button bytes (right X, right Y, left X, left Y; 00h–FFh, 80h centred).
- **L3 and R3:** button bits 1 and 2.
- **The configuration commands:** 43h to enter and leave configuration, 44h to set analog or digital and lock the mode, 45h and the constant queries.
- **The mode the pad starts in.**
- **4Dh,** the rumble mapping, is 7b's.

**Reference.** psx-spx, controllers and memory cards: the analog controller's ID bytes, stick bytes and configuration commands. ProjectPSX: `Controller.cs` and `DigitalController.cs`, the shape the analog pad joins (and their absence of any analog mode, the reason this is iStation's own). The design: contract row C54 and gap G4. The spike's evidence above. A PS2's DualShock 2 (pressure-sensitive buttons) belongs to v2.x and Play!.

## Testing

Hermetic tests with programs built in code.

- **Digital mode.** A poll returns ID 41h and two button bytes.
- **Analog mode.** After 43h, 44h (analog) and 43h, a poll returns 73h and six bytes, the sticks as set through `setPad(port:state:)`.
- **The lock.** A locked mode refuses the Analog button.
- **The digital type.** A port set to `.digital` behaves exactly as 6e's pad.
- **The mapping.** Full deflection in each direction gives 00h or FFh, centre 80h, up 00h.

## Open questions

| Question | Status | Answer |
|---|---|---|
| The mode an analog pad powers on in | `[default]` | An analog pad powers on in digital mode, as the hardware does; a game switches it with 44h, and a lock it sets holds. Games that know nothing of analog then see the digital pad they expect. |
| A dead zone | `[default]` | No dead zone in the core; the input service passes the stick's value unchanged, and a dead zone, if one is needed, is a setting later. |
| The Analog button's default element | `[default]` | The DualShock's Analog button has no default element (the DualSense, Xbox and MFi controllers have none); 7c offers it in the mapping. |
| The left stick and the direction pad | `[default]` | The left stick doesn't drive the direction pad in digital mode. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-22 | The analog pad, rumble and their settings are v0.3.0's, a new track 7 from the controller spike. | the user |
| 2026-11-22 | Both ports carry a pad; 6e builds the second slot. | the user |

## Out of scope

- Rumble (7b).
- The pad type's setting and port 2's mapping (7c).
- The PS2's DualShock 2 (v2.x).

## Links

- **Blocked by:** [6e](../v0.2.0/interface-pads.md) · **Blocks:** [7b](dualshock-rumble.md), [7c](controllers-pad-type-rumble-and-player-two.md) · **Relates to:** [6e](../v0.2.0/interface-pads.md) (the digital pad this joins)
