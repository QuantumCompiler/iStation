# IST-6e · The narrow interface: pads

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🟢 Ready |
| **Fix version** | v0.2.0 |
| **Component** | Business `ps1` (the ports device), Business `session`, the input service over GameController, both apps' Info.plist |
| **Labels** | `narrow-interface`, `controllers`, `game-controller` |
| **Epic** | Track 6 · The narrow interface, an item per gap |
| **Blocked by** | — |
| **Blocks** | [IST-5j](controllers-settings.md), [IST-6f](interface-memory-cards.md), [IST-7a](../v0.3.0/dualshock-analog-pad.md), [IST-5o](../ios/v0.4.0/iphone-player.md) |
| **Reporter** | The design of 2026-11-21 (gap G4), amended by the controller spike of 2026-11-22 |
| **Created** | 2026-11-21 |

---

## Summary

Gap G4 of the design: buttons reach the console (contract rows C28, C29, C54). Today the console's controller ports are a stub answering every byte with 0xFF and no acknowledge, so no button reaches a game. This item ports ProjectPSX's ports and digital pad with both slots, adds `setPad(port:buttons:)` through the session, and feeds it from GameController input, with the PS button claimed during play.

## Description

### User story

**As** a player with a controller or a keyboard, **I want** my buttons to reach the console, port by port, **so that** I can play a game, with a second controller playing on port 2.

### Background

ProjectPSX's ports are `Devices/Input/JOYPAD.cs` with a digital pad, `Controller.cs` and `DigitalController.cs`. The host presses and releases buttons through `JoyPadDown`/`JoyPadUp(GamepadInputsEnum)` (`ProjectPSX/Core/ProjectPSX.cs:66–68`, `Devices/Input/GamepadInputsEnum.cs`). ROADMAP v0.2.0's line "Pads and memory cards, through the GameController framework" owns this; the memory-card half is 6f ([IST-6f](interface-memory-cards.md)). On the app side, GameController delivers each controller's and the keyboard's state, which reaches the console as one value per port.

**The controller spike (2026-11-22)** checked this against real hardware. Measured, not guessed: a probe app signed ad-hoc with the App Store routine's macOS entitlements (App Sandbox, read-only user-selected files, `allow-jit`), macOS 27.0.1, SDK 27.2, the user's DualSense over Bluetooth in three runs. It found six things this document didn't say, each now below: port 2 has no reference to port (W2); controllers and the keyboard appear only after launch (W5); `isPressed` is no threshold (W6); two buttons belong to the system (W7); the handoff to the session's thread (W8); and focus (W9). The iOS app's declarations (W10's half) are here too; the analog pad (W3) is 7a and rumble (W4) is 7b.

### Evidence

1. **The stub today.** The console's controller ports are a stub (`source/business/ps1/DeviceStubs.swift:77`, `PortsStub`) answering every byte with 0xFF and no acknowledge, so no button reaches a game.
2. **ProjectPSX has one slot.** ProjectPSX answers the second slot with 0xFF every time (`JOYPAD.cs:93`, its `desiredSlotNumber == 1` branch) and builds one pad (`ProjectPSX.cs:30`).
3. **No new permission** (the spike, 2026-11-22). GameController worked inside the sandbox with no Bluetooth or USB entitlement, no usage string and no CoreBluetooth: the DualSense connected as `GCDualSenseGamepad` (category "DualSense"), battery 0.95. Pairing is System Settings' job, and GameController treats Bluetooth and USB controllers alike, so "Bluetooth controllers" is this item plus 5j.
4. **The design's mapping is right on hardware** (the spike). Faces by position (Button A Cross, B Circle, X Square, Y Triangle), the shoulders and triggers, the direction pad, Select on the Options (Create) button and Start on the Menu (Options) button: all 14 digital buttons arrived as the right PS1 bit across two runs.
5. **W2 — port 2.** The design's HUD reads "Port 1: Wireless Controller · Port 2: Keyboard" (`lib/documentation/design/darwin/html/main.html`, `P.ports`), and two controllers mean two players; ProjectPSX has no second slot (item 2).
6. **W5 — readiness.** At launch `GCController.controllers()` was empty and `GCKeyboard.coalesced` nil; `GCControllerDidConnect` came 110 ms later for a controller already on, `GCKeyboardDidConnect` 42 and 57 ms later in two runs. A service that reads state at start sees "no controller", and Settings would flash the no-controller board.
7. **W6 — thresholds.** On a snapshot controller (`GCController.withExtendedGamepad()`) a trigger reads `isPressed` between 0.001 and 0.01, and a stick's direction at 0.3; seven mapping checks passed, the eighth (L2 at 0.05) read pressed. The DualSense's L2 and R2 registered on hardware, but the threshold must be iStation's.
8. **W7 — the system's buttons.** On the DualSense, `Button Home` (PS) and `Button Options` (Create, which is Select) are bound to system gestures (`isBoundToSystemGesture`). In the first run, pressing PS took the user out of the probe (it resigned active). In the second, with Home's `preferredSystemGestureState = .disabled`, PS pressed several times left the probe in front, but neither PS nor the touchpad click reached its `pressedChangedHandler`, while the shoulders, stick clicks and sticks did. macOS 27 and iOS 27 add `GCControllerHomeButtonSettingsManager`: read in that run, its system action was 0 ("other") and its in-app action 0 ("system default"), neither customized; it needs `#available` on the macOS 14 and iOS 17 targets.
9. **W8 — the handoff.** The session runs off the main actor (5b) while GameController calls back on the main queue; `Synchronization.Atomic` fails to compile against the macOS 14 target ("only available in macOS 15.0 or newer"), and the targets are macOS 14 and iOS 17 (`lib/src/darwin/Package.swift:103`). One read of all 14 elements takes 1.5 µs (200,000 reads in 0.30 and 0.31 s, two runs), so reading on the main actor per change costs nothing.
10. **W9 — focus.** `GCController.shouldMonitorBackgroundEvents` is false by default on macOS (the header; false at launch in every run): input stops while another app is in front. The probe logged no events in its two inactive spans.
11. **No controller declarations today.** Neither app declares `GCSupportedGameControllers` or `GCSupportsControllerUserInteraction`: the targets set only the category, scene, launch-screen and orientation keys (`iStation.xcodeproj/project.pbxproj:432–435, 455–458, 492, 525`).

## Acceptance criteria

- [ ] **Given** the ports device replacing `PortsStub` with both slots, **when** `setPad(port:buttons:)` sets a port's buttons, **then** they reach a program's polls on each port, tested as in Testing.
- [ ] **Given** a controller or the keyboard, **when** its buttons are pressed, **then** they reach the console through the session, port by port.
- [ ] **Given** a game running, **when** the PS button is pressed during play, **then** it doesn't leave iStation (the user's run with a controller, as the spike's second run).
- [ ] Both apps declare controller support in their Info.plist.
- [ ] `swift test` and the strict build pass.

## Constraints

- **The clean room.** The port and pad come only from ProjectPSX, iStation's own code and psx-spx ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)). Port 2 is iStation's own (Technical approach), and its file says so.
- **Business imports no Apple framework.** GameController stays out of `ps1` and `session`; the core takes plain button bits.
- **The interface stays narrow.** One value per port per frame, not callbacks ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md)).
- **Tests and previews never touch the real home folder.** The input code is tested over GameController's snapshot controllers, never a live device.
- **Recorded comparisons keep both ports empty.** The ProjectPSX trace host empties them so the three consoles agree (`tools/projectpsx-trace/README.md`), and a pad plugged in changes the boot's traces.

## Technical approach

| File | Change |
|---|---|
| `source/business/ps1/DeviceStubs.swift:77` (`PortsStub`) | Replaced by the ports device in Business `ps1`, ported from ProjectPSX's `JOYPAD.cs` and `DigitalController.cs`, with **both slots** |
| `PS1Console` | `setPad(port: Int, buttons: PS1PadButtons)`, with `PS1PadButtons` an `OptionSet` of the 14 digital buttons |
| Business `session` (5b) | `setPad(port:buttons:)` on the session latches the latest value and applies it before each `runFrame()` |
| The input service, over `GCController` and `GCKeyboard` | New; its module is an open question (Open questions) |
| Both apps' Info.plist (neither declares them today: Evidence, item 11) | Add `GCSupportedGameControllers` (`ProfileName` `ExtendedGamepad`) and `GCSupportsControllerUserInteraction`, the keys Xcode's own definitions name for controller support (`DVTCorePlistStructDefs`) |
| `tests/business/ps1/` | A code-built program polls each port through the port protocol and sees exactly the bits set |
| `tests/business/session/` | The latched value applied per frame |
| The input service's tests | Over snapshot controllers |

**The second slot.** ProjectPSX answers the second slot with 0xFF every time and builds one pad (Evidence, item 2), so the second slot, chosen by JOY_CTRL's slot bit as psx-spx describes, is iStation's own code: a deliberate divergence, named in the file.

**`PS1PadButtons`** follows psx-spx's bit order: Select, Start, the four directions, L2, R2, L1, R1, Triangle, Circle, Cross, Square; bits 1–2, L3 and R3, are 7a's.

**The input service** maps elements to `PS1PadButtons` per port with the design's defaults, assigns devices to ports, claims the system's buttons during play and releases every button when iStation loses focus.

**Reference.** The design: contract rows C27–C29 and C54 and gap G4 on the `Contract` board; the mapping table on `Mac-SettingsControllers` (`main.html`, `MAPPING`). ProjectPSX: the files above. Public documentation: psx-spx's controllers and memory cards chapter. Apple's SDK: `GCController.h` (`shouldMonitorBackgroundEvents`, `controllerWithExtendedGamepad`), `GCControllerElement.h` (`preferredSystemGestureState`), `GCControllerHomeButtonSettingsManager.h`. In-house: the JIT probe's sandboxed probe app (`tools/jit-probe/`), the pattern the controller probe followed.

## Testing

Hermetic tests only: no live device, the input code over snapshot controllers.

- **The ports (`tests/business/ps1/`).** A program built in code polls each port and sees exactly the bits set; with nothing plugged in, the BIOS's poll sees no pad on either port, as today.
- **The session (`tests/business/session/`).** The latched value applied per frame.
- **The mapping over snapshot controllers.** Every button of the design's table, the trigger threshold (0.05 doesn't press, 0.5 does), and release on focus loss.

## Open questions

| Question | Status | Answer |
|---|---|---|
| The pad type: the design shows "Digital pad" | `[default]` | A digital pad only here; the pad type (digital, analog) and sticks are 7a's. |
| The handoff to the session (W8: no atomics below macOS 15) | `[default]` | The input service pushes each change from the main actor to the session's `setPad(port:buttons:)`, which latches it and applies it before the next `runFrame()`. |
| The input service's module: it is no Presentation place, so it takes no `Views/` | `[default]` | The input service is a new Infrastructure module, `Gamepads` (`Module(.infrastructure, "Gamepads")`), wrapping GameController in `Sendable` values — connections, each frame's element states, the system's buttons, and 7b's haptics — with the mapping to `PS1PadButtons` in Business `session`. Below the session, it keeps GameController out of Business, and snapshot controllers test it under `swift test`. |
| How the service starts (W5) | `[default]` | The service starts from `GCControllerDidConnect`, `GCKeyboardDidConnect` and their disconnects, never from a read at launch. |
| The trigger threshold and the sticks (W6) | `[default]` | L2 and R2 press at a value of 0.5; on the digital pad the sticks drive nothing. |
| The Create (Options) button: its binding is measured; the action it triggers isn't | `[default]` | The Create (Options) button is claimed during play too, so a held Select takes no screenshot. |
| The PS button's press while claimed (W7) | `[default]` | While the PS button is claimed, its press toggles Pause through the session when it reaches the app; the second run saw it not reach the probe, so a live run decides (the user's), and without it the button is only claimed. |
| Buttons held when iStation loses focus | `[default]` | When iStation loses focus, every port's buttons are released, so a held button doesn't stay down. |
| Assigning devices to ports (the design's "Port 2: Keyboard") | `[default]` | A new controller takes the lowest free port; the keyboard takes port 1 when no controller does, and the next free port otherwise. |
| The apps' declarations: whether the Mac App Store reads them isn't verified | `[default]` | Both apps declare `ExtendedGamepad` and controller interaction; how the array key reaches the generated Info.plist is the builder's. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, with core internals left as open calls, and the screens are gated on them | the user |
| 2026-11-22 | Both ports carry a pad: a second controller plays on port 2 | the user |
| 2026-11-22 | iStation claims the PS (Home) button while a game runs — `preferredSystemGestureState = .disabled` — so it no longer leaves the game, and gives it back on pause and stop | the user |
| 2026-11-22 | When another app comes to the front, the game keeps running and input stops: `shouldMonitorBackgroundEvents` stays false | the user |

## Out of scope

- The analog pad (7a, [IST-7a](../v0.3.0/dualshock-analog-pad.md)).
- Rumble (7b, [IST-7b](../v0.3.0/dualshock-rumble.md)).
- Their settings and port 2's mapping (7c, [IST-7c](../v0.3.0/controllers-pad-type-rumble-and-player-two.md)).

## Links

- **Blocked by:** — (gated on 5b, the session it latches into, which shipped 2026-11-22)
- **Blocks:** [IST-5j](controllers-settings.md) · [IST-6f](interface-memory-cards.md) · [IST-7a](../v0.3.0/dualshock-analog-pad.md) · the iPhone's on-screen pad, [IST-5o](../ios/v0.4.0/iphone-player.md)
- **Relates to:** [IST-7b](../v0.3.0/dualshock-rumble.md) · [IST-7c](../v0.3.0/controllers-pad-type-rumble-and-player-two.md)
