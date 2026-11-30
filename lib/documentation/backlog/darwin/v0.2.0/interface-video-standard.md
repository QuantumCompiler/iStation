# The narrow interface: the video standard

**What / why.** Gap G12 of the design: whether a game runs at 50 or 60 frames a second (contract row C25). Until it's known, the session paces at 60 (5b) and the HUD shows frames per second without a target, so nothing claims full speed. The GPU's status word carries the standard in bit 20: ProjectPSX sets it from its `isPal` flag (`Devices/GPU/GPU.cs:216`) and changes the vertical timing with it (`:1149–1150`, 314 lines for PAL, 263 for NTSC). iStation's GPU has both today: its `status` word (`source/business/ps1/GPU.swift:120`) carries `isPAL`, which the display-mode command GP1(08h) sets with the field's lines (`:171`, `:188–215`), ported in v0.0.1. This item reports the standard through `PS1Console`, has the session pace to it, and gives the HUD a target: "60 fps", or "52 of 60 fps" when behind.

**Core constraint(s).**
- **The clean room**: from ProjectPSX and psx-spx only ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)).
- Business imports no Apple framework; the member is a plain value read between frames.

**Seam + files.**
- Business, `ps1`: `PS1Console.videoStandard: PS1VideoStandard` (`.ntsc`, `.pal`) from GPUSTAT bit 20.
- Business, `ps1`: PAL's picture height. 6b cuts `PS1Console.picture` from GP1(07h)'s range capped at 240 lines, or 480 interlaced (`PS1Picture.swift`); psx-spx gives PAL's full screen as 288 lines, 576 interlaced, so this item lifts the cap for PAL, with a test of PAL's rows beside NTSC's.
- Business `session` (5b): paces to 60 or 50.
- Presentation `player`: the HUD's frames-per-second text with its target.
- Tests: `tests/business/ps1/` (a code-built program switching to PAL), `tests/business/session/` (50 frames a second for PAL).

**Reference.** The design: contract rows C08 and C25 and gap G12 on the `Contract` board. ProjectPSX: `Devices/GPU/GPU.cs` as above. Public documentation: psx-spx's GPU status register.

**Decisions made** (dated):
- 2026-11-21: each screen's gaps get interface items, track 6, and the screens are gated on them (the user's call).
- 2026-11-29: PAL's picture height is this item's: 6b's cut caps every picture at 240 or 480 lines, per its own decision, and the console runs NTSC (the user's call, 2026-11-07). Found by 6b's review; the agent's call, flagged for veto.
- 2026-11-29: no longer gated on 6b. The display-mode command it waited for has been in the GPU since v0.0.1 (`GPU.swift:171`, `:188–215`). 6b's split moved the rest of the GPU to 8a, and this item needs none of it. This was found at 6b's split; it is the agent's call, flagged for veto.

**Open calls:**
- [default: the HUD shows "60 fps" at speed and "52 of 60 fps" when behind] The design doesn't draw the second form yet: add its preset and board in the design in the same change.

**Guardrail(s).** The tests above.

**Acceptance criteria:**
- [ ] A PAL picture keeps its 288 lines, or 576 interlaced.
- [ ] `videoStandard` reports PAL and NTSC from GPUSTAT; the session paces to it; the HUD shows the target as designed, its board added to the design.
- [ ] `swift test` and the strict build pass.

**Scope note.** v0.2.0, track 6. Workable now: GPUSTAT's PAL bit and GP1(08h) already exist.
