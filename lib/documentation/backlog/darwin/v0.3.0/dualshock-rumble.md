# IST-7b · Rumble

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🔒 Blocked |
| **Fix version** | v0.3.0 |
| **Component** | `ps1`'s analog pad, `session` and 6e's input service (`Gamepads`) |
| **Labels** | `controllers`, `rumble`, `haptics` |
| **Epic** | Track 7 · The DualShock, from the controller spike |
| **Blocked by** | [IST-7a](dualshock-analog-pad.md) |
| **Blocks** | [IST-7c](controllers-pad-type-rumble-and-player-two.md) |
| **Reporter** | The controller spike of 2026-11-22 (wall W4) |
| **Created** | 2026-11-22 |

---

## Summary

The DualShock's two vibration motors, which a game drives through the pad once it has mapped them, are rendered by nothing once 7a's analog pad exists. This item makes the core report each port's motor levels and plays them in a modern controller's grips through GameController's haptics.

## Description

### User story

**As** a player with a DualSense, **I want** a game's rumble to shake my controller's grips, **so that** the DualShock's two motors are felt as the game drives them.

### Background

Wall W4 of the controller spike (2026-11-22): the DualShock has two vibration motors, a small one that is on or off and a large one with a level, which a game drives through the pad once it has mapped them (psx-spx, the 4Dh command). With 7a's analog pad nothing renders them. A modern controller can, each motor playing in its own grip: the DualShock's large motor sits in the left grip, its small one in the right.

### Evidence

1. **W4 — nothing renders the motors.** With 7a's analog pad, the motors a game maps with 4Dh and drives in the poll reach no output (the controller spike, 2026-11-22).
2. **The DualSense's haptics localities.** Measured, not guessed (2026-11-22, the spike's first live run under the App Store routine's sandbox): the user's DualSense reported `GCDeviceHaptics` with the localities All, Default, Handles, Left Handle and Right Handle, which lets each motor play in its own grip.

## Acceptance criteria

- [ ] **Given** a program built in code that maps the motors with 4Dh and sends their bytes, **when** it runs, **then** `rumble(port:)` reports the motors it drives, tested as in Testing.
- [ ] **Given** the user's DualSense and a rumbling game, **when** the game rumbles, **then** the DualSense's grips shake (the user's run).
- [ ] `swift test` and the strict build pass.

## Constraints

- **The clean room.** ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)) ProjectPSX has no rumble, so the motors are **iStation's own code from psx-spx**, in 7a's analog pad; MIT header, no provenance line ([ADR 0014](../../../adrs/darwin/own-code-is-mit-and-derived-code-keeps-its-notice.md)).
- **Business imports no Apple framework.** CoreHaptics and `GCDeviceHaptics` stay in 6e's input service (the `Gamepads` module, 6e's default); the core reports levels.
- **The interface stays narrow.** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md)) One rumble value per port per frame, read after `runFrame()`.
- **Hot paths stay concrete.** The pad records the motors' bytes as it receives them, with no allocation and no callback.

## Technical approach

| File | Change |
|---|---|
| Business, `ps1` (7a's analog pad) | Keeps the 4Dh mapping and the motors' bytes from each poll. `PS1Console.rumble(port: Int) -> PS1Rumble`, with `PS1Rumble` the small motor's on-or-off and the large motor's level (0–255). |
| Business, `session` | Reads each port's rumble after each frame and hands changes to the input service. |
| 6e's input service (`Gamepads`) | A `CHHapticEngine` per grip from `GCDeviceHaptics.createEngine(withLocality:)`, a continuous haptic event per motor, its intensity updated when the level changes, stopped on pause, stop and disconnect. |
| `tests/business/ps1/` | A program built in code maps the motors with 4Dh and sends their bytes; `rumble(port:)` reports them. |
| The input service's tests | Over a fake haptics sink. |

**Reference.** psx-spx, controllers: the analog controller's 4Dh command and the motor bytes in the poll. Apple's SDK: `GCDeviceHaptics.h` (`supportedLocalities`, `createEngineWithLocality:`) and CoreHaptics. The spike's evidence above. ProjectPSX: none.

## Testing

Both suites are hermetic; the live check is the user's.

- **`tests/business/ps1/`.** The program above, and a pad with no 4Dh mapping reports no rumble.
- **The input service's tests.** The input service starts, changes and stops a fake sink's events as the levels change and on pause, stop and disconnect.
- **Live check.** The user's run with a DualSense and a game that rumbles.

## Open questions

| Question | Status | Answer |
|---|---|---|
| How do the motors map onto a controller's haptics? | `[default]` | The large motor plays in the left grip at its level ÷ 255, the small motor in the right grip at full intensity; a controller with one locality plays both through it; one without haptics plays nothing. |
| Is rumble on by default? | `[default]` | Rumble is on by default; 7c's setting turns it off per port. |
| When do the motors stop? | `[default]` | Every motor stops when the session pauses or stops, when the controller disconnects and when iStation loses focus. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-22 | The analog pad, rumble and their settings are v0.3.0's, track 7. | the user |

## Out of scope

- The DualSense's adaptive triggers and light bar colours.
- Haptics on the iPhone itself.

## Links

- **Blocked by:** [IST-7a](dualshock-analog-pad.md) · **Blocks:** [IST-7c](controllers-pad-type-rumble-and-player-two.md) · **Relates to:** [IST-6e](../v0.2.0/interface-pads.md) (the input service)
