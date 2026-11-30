# The narrow interface: the picture and VRAM

**What / why.** This is gap G1 of the design: the app gets each frame's picture through `PS1Console`, and personal builds get VRAM. Contract rows C21, C22 and C45 wait on it, and so does v0.1.0's gate (the BIOS's shell and a homebrew PS-EXE drawing in the macOS app). It also carries ROADMAP v0.1.0's third line: EmuKit's Metal presentation of frames.
- **Split on 2026-11-29.** The GPU and its rasterizer were 8a, shipped the same day ([Milestone AA](../../../assistant/darwin/MILESTONES.md#milestone-aa--the-gpu-and-its-software-rasterizer)), and VRAM recorded from SwanStation and compared was 8b ([Milestone AB](../../../assistant/darwin/MILESTONES.md#milestone-ab--vram-against-swanstation)). This document keeps three parts: the interface member that hands a frame to the app, the personal-build VRAM snapshot, and the Metal `FrameView`.
- **Since 8a, VRAM holds what the guest drew.** The GPU gives this document what it cuts the picture from, read between frames: `withVRAM(_:)` (1024 × 512 halfwords), `displayStartX` and `displayStartY` (GP1(05h)), `displayY1` and `displayY2` (GP1(07h)), `horizontalResolution` (256, 320, 368, 512 or 640), `verticalResolution` (480 only with interlace, else 240), `is24Bit` and `displayDisabled` (GP1(08h) and (03h)). GP1(06h)'s horizontal range stays internal: the width is the mode's.
- **ProjectPSX hands its host VRAM and the display's geometry** through `IHostWindow` (`ProjectPSX/Host/IHostWindow.cs`): `Render(int[] vram)`, `SetDisplayMode(horizontalRes, verticalRes, is24BitDepth)`, `SetHorizontalRange`, `SetVerticalRange` and `SetVRAMStart`. Its host cuts the picture itself. Here the console cuts it, so that the app receives a picture rather than VRAM.

**Core constraint(s).**
- **The clean room**: core code comes only from ProjectPSX, iStation's own code and public documentation (psx-spx). A GPL emulator is a black box whose recorded VRAM may be compared, never read ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)).
- Business imports no Apple framework: the core hands pixels as plain values, and Metal lives in Presentation.
- Per-pixel code uses concrete types and no allocation per frame ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §4).
- The VRAM snapshot is a personal-build tool ([ADR 0026](../../../adrs/darwin/two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md)).

**Seam + files.**
- **Business, `ps1`**:
  - `PS1Console.picture: PS1Picture?`, refreshed by `runFrame()`: its width, height, whether it is 15- or 24-bit, and the display area's pixels, cut from 8a's VRAM;
  - under `PERSONAL_BUILD`, `vramSnapshot` (1024 × 512 at 16 bits), read through 8a's `GPU.withVRAM(_:)`.
- **Presentation, `player`**: a `FrameView`, an `MTKView` in an `NSViewRepresentable` (and a `UIViewRepresentable` for the iPhone later). It uploads each picture's raw rows to a texture, converts 15- or 24-bit pixels in its fragment shader, and draws the latest picture only, nearest-neighbour unless smoothing is on.
- **Tests**: `tests/business/ps1/` (a frame drawn by a code-built program gives the expected dimensions and pixels); `tests/presentation/player/` (the picture's size and shape for each mode).
- **The design**: in the same change, the `Contract` board's G1 change (`html/Contract.dc.html`) names `PS1Picture`. It carries the display area's raw rows and their mode, one per vertical blank, replaced in place and converted by Metal's shader.

**Reference.**
- **The design**: contract rows C21, C22 and C45 and gap G1 on the `Contract` board; the `Layout` board's "The picture" row.
- **ProjectPSX**: `Host/IHostWindow.cs`, and `Devices/GPU/GPU.cs`, which sets GPUSTAT's PAL bit (bit 20) and 24-bit bit (bit 21) at `:216–217`.
- **Public documentation**: psx-spx's GPU display modes and display control commands.

**Decisions made** (dated):
- 2026-11-21: each screen's gaps get interface items, track 6, with core internals left as open calls, and the screens are gated on them (the user's call).
- 2026-11-22: the core hands the display area's raw 15- or 24-bit rows and their mode. The conversion to a texture's format happens in the Metal shader, keeping pixel formats out of the core and the copy out of the hot path (the default, confirmed by the user).
- 2026-11-22: one picture per vertical blank, replaced in place, never queued; the session (5b) presents the latest (the default, confirmed by the user).
- 2026-11-22: the split happens before anyone builds: the GPU's document is written with `/istation-backlog-create-item` and takes its own v0.1.0 row ahead of this one. Building the GPU is core work for a session that has read no GPL emulator's source (the default, confirmed by the user).
- 2026-11-29: split into three documents: 8a (the GPU and its software rasterizer), 8b (VRAM recorded from SwanStation and compared) and this one, which keeps the picture member, the VRAM snapshot and the Metal presentation and is gated on 8a. The new items take track 8, in the build order 8a, 8b, 6b, 5g (the user's call).
- 2026-11-29: the display area cut as psx-spx describes it: the area starts at GP1(05h)'s VRAM start and wraps at VRAM's edges. Its width is GP1(08h)'s horizontal resolution (256, 320, 368, 512 or 640). Its height is GP1(07h)'s vertical range in lines, doubled at 480 lines and capped at 240 or 480. ProjectPSX's host is handed the same values through `IHostWindow` and crops itself. (the default, confirmed by the user)

**Open calls:** none — all answered 2026-11-29.

**Guardrail(s).** Hermetic tests over a program built in code that fills a known rectangle: the picture's size, mode and pixels match. VRAM compared with SwanStation's recorded VRAM is 8b's guardrail.

**Acceptance criteria:**
- [ ] `PS1Console.picture` gives each frame's display area, and the VRAM snapshot exists in personal builds only.
- [ ] A frame from a code-built program draws through `FrameView` at the right size.
- [ ] `swift test` and the strict build pass.

**Scope note.** v0.1.0, track 6. Its gate, 8a, shipped. Unblocks 5g (the picture on screen), and through it 5l's thumbnails and 5o's iPhone picture. Out of scope: the GPU (8a), VRAM's recording and comparison (8b), and PAL's pacing (6h).
