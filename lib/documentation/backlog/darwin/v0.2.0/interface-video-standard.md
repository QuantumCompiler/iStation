# IST-6h · The narrow interface: the video standard

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🟢 Ready |
| **Fix version** | v0.2.0 |
| **Component** | Business `ps1` and `session`, Presentation `player` (the HUD) |
| **Labels** | `narrow-interface`, `video-standard`, `pacing`, `hud` |
| **Epic** | Track 6 · The narrow interface, an item per gap |
| **Blocked by** | — |
| **Blocks** | — |
| **Reporter** | The design of 2026-11-21 |
| **Created** | 2026-11-07 |

---

## Summary

Gap G12 of the design: whether a game runs at 50 or 60 frames a second (contract row C25) isn't known, so the session paces at 60 and the HUD shows frames per second without a target. This item reports the standard through `PS1Console`, has the session pace to it, and gives the HUD a target: "60 fps", or "52 of 60 fps" when behind.

## Description

### User story

**As** a player, **I want** the session to run a game at its own video standard's rate, 50 or 60 frames a second, and the HUD to show that target, **so that** the HUD can say whether the game is at full speed.

### Background

Gap G12 of the design: whether a game runs at 50 or 60 frames a second (contract row C25). Until it's known, the session paces at 60 (5b) and the HUD shows frames per second without a target, so nothing claims full speed. Workable now: GPUSTAT's PAL bit and GP1(08h) already exist.

### Evidence

1. **The GPU's status word carries the standard in bit 20.** ProjectPSX sets it from its `isPal` flag (`Devices/GPU/GPU.cs:216`) and changes the vertical timing with it (`:1149–1150`, 314 lines for PAL, 263 for NTSC).
2. **iStation's GPU has both today.** Its `status` word (`source/business/ps1/GPU.swift:120`) carries `isPAL`, which the display-mode command GP1(08h) sets with the field's lines (`:171`, `:188–215`), ported in v0.0.1.
3. **PAL's picture height is cut short today.** 6b cuts `PS1Console.picture` from GP1(07h)'s range capped at 240 lines, or 480 interlaced (`PS1Picture.swift`); psx-spx gives PAL's full screen as 288 lines, 576 interlaced.

## Acceptance criteria

- [ ] **Given** the console in PAL, **when** a picture is cut, **then** it keeps its 288 lines, or 576 interlaced.
- [ ] **Given** a program that sets PAL or NTSC, **when** it runs, **then** `videoStandard` reports PAL and NTSC from GPUSTAT; the session paces to it; the HUD shows the target as designed, its board added to the design.
- [ ] `swift test` and the strict build pass.

## Constraints

- **The clean room.** From ProjectPSX and psx-spx only ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)).
- **Business imports no Apple framework.** The member is a plain value read between frames.

## Technical approach

| File | Change |
|---|---|
| Business, `ps1`: `PS1Console` | `PS1Console.videoStandard: PS1VideoStandard` (`.ntsc`, `.pal`) from GPUSTAT bit 20. |
| Business, `ps1`: `PS1Picture.swift` | PAL's picture height. 6b cuts `PS1Console.picture` from GP1(07h)'s range capped at 240 lines, or 480 interlaced; psx-spx gives PAL's full screen as 288 lines, 576 interlaced, so this item lifts the cap for PAL, with a test of PAL's rows beside NTSC's. |
| Business `session` (5b) | Paces to 60 or 50. |
| Presentation `player` | The HUD's frames-per-second text with its target. |
| `tests/business/ps1/` | A code-built program switching to PAL. |
| `tests/business/session/` | 50 frames a second for PAL. |

**Reference.** The design: contract rows C08 and C25 and gap G12 on the `Contract` board. ProjectPSX: `Devices/GPU/GPU.cs` as above. Public documentation: psx-spx's GPU status register.

## Testing

- **`tests/business/ps1/`.** A code-built program switching to PAL, with a test of PAL's rows beside NTSC's.
- **`tests/business/session/`.** 50 frames a second for PAL.
- **Gate:** `swift test` and the strict build.

## Open questions

| Question | Status | Answer |
|---|---|---|
| How does the HUD show the target? | `[default]` | The HUD shows "60 fps" at speed and "52 of 60 fps" when behind. The design doesn't draw the second form yet: add its preset and board in the design in the same change. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-21 | Each screen's gaps get interface items, track 6, and the screens are gated on them. | the user |
| 2026-11-29 | PAL's picture height is this item's: 6b's cut caps every picture at 240 or 480 lines, per its own decision, and the console runs NTSC (the user's call, 2026-11-07). Found by 6b's review. | the agent's call, flagged for veto |
| 2026-11-29 | No longer gated on 6b. The display-mode command it waited for has been in the GPU since v0.0.1 (`GPU.swift:171`, `:188–215`). 6b's split moved the rest of the GPU to 8a, and this item needs none of it. This was found at 6b's split. | the agent's call, flagged for veto |

## Links

- **Relates to:** 6b (the picture's cut, shipped) · 5b (the session, shipped) · 8a (the rest of the GPU, shipped) · the design's [`design/darwin/`](../../../design/darwin/README.md) mirror
