# The GPU and its software rasterizer

**What / why.** ROADMAP v0.1.0's first line, split out of 6b on 2026-11-29: the PS1 GPU, ported from ProjectPSX, so that a frame's VRAM holds what the guest drew. Without it nothing reaches the screen, and v0.1.0's gate (the BIOS's shell and a homebrew PS-EXE drawing in the macOS app, VRAM matching SwanStation's) can't be met.
- **Today the console's GPU keeps timing only** (`source/business/ps1/GPU.swift`). GP0 words are dropped (`writeGP0`, `:152`) and GPUREAD reads 0 (`:155`). GPUSTAT's drawing bits 0–12 read 0 (`status`, `:120`). GP1 handles 00h, 02h–04h and 06h–08h (`writeGP1`, `:158`); 01h, 05h, 09h and 10h–1Fh are ignored.
- **DMA already feeds the GPU.** It hands GP0 one word at a time, in block mode (`DMA.swift:296`) and down a linked list (`linkedList`, `:314`, `:326`). VRAM-to-RAM reads GPUREAD (`:280`). So the GPU's words arrive however the guest sends them.
- **ProjectPSX's GPU** is `Devices/GPU/GPU.cs`, 1,267 lines at the reference's pin `f4dc13aea42d` ([projectpsx-trace](../../../../src/darwin/tools/projectpsx-trace/README.md)), with `VRAM.cs` and `VRAM1555.cs`. Its timing (`:168–195`) is ported. This item ports the rest:
  - GP0's command buffer and size table (`:338–355`, `:1247–1265`) and its dispatch (`:373–406`);
  - the VRAM fill (`:414–440`), VRAM-to-VRAM copy (`:868–897`), CPU-to-VRAM upload (`:899–919`, `:280–336`) and VRAM-to-CPU download through GPUREAD (`:921–943`, `:234–244`, `:303–318`);
  - the settings commands E1h–E6h (`:984–1040`) and GP0(1Fh)'s interrupt (`:442–445`);
  - the rasterizer: polygons (`:447–631`), lines and polylines (`:633–746`), rectangles (`:748–866`), texels with their CLUTs and the texture window (`:945–978`), semi-transparency (`:1173–1200`);
  - GP1's remaining commands, 01h, 05h, 09h and 10h's GPU info (`:1042–1171`), and GPUSTAT's bits 0–12 (`:204–232`).
- **It hands nothing to the app.** The picture member, the personal-build VRAM snapshot and the Metal presentation are 6b's. Recording VRAM from SwanStation and comparing it is 8b's.

**Core constraint(s).**
- **The clean room**: ported from ProjectPSX (MIT), each deliberate divergence iStation's own from psx-spx ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)). Every new file names `Devices/GPU/GPU.cs` (or `VRAM.cs`) as its source and keeps ProjectPSX's notice ([ADR 0014](../../../adrs/darwin/own-code-is-mit-and-derived-code-keeps-its-notice.md); `portedModulesNameTheirSources`). SwanStation is a black box: its VRAM may be compared (8b), never its source read. This is core work: a session that has read a GPL emulator's source doesn't build it, and every subagent given a part of it is told so in its prompt.
- **Hot paths** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §4): the per-word decode and the per-pixel loops use concrete types. They allocate nothing per command or per frame: ProjectPSX's `stackalloc` vertex spans become fixed storage. Every stored `var` the GPU touches per word or per pixel is `@exclusivity(unchecked)`, as the GPU's are today.
- **The core is optimized in every build** ([ADR 0027](../../../adrs/darwin/the-cores-are-optimized-in-every-build.md)), so asserts are compiled out: a guest's bad command is handled as the hardware handles it (psx-spx), never trapped.
- Business imports no Apple framework: VRAM is plain memory the console owns.
- A guest can never make the host misbehave: every coordinate, size and transfer is masked or clipped to VRAM's 1024 × 512 (`& 0x3FF`, `& 0x1FF`, as ProjectPSX masks); a command that would never end is bounded.
- An unknown GP0 command is a no-op and an unknown GP1 command is ignored. ProjectPSX logs both and waits for console input on GP1's (`:1058`).

**Seam + files.**
- Business, `ps1`. The `GPU` class grows; its files split so each can be reviewed alone:
  - `GPU.swift` (timing, GPUSTAT, GPUREAD, GP1);
  - `GPUCommands.swift` (GP0's buffer and dispatch, the transfers, the settings);
  - `GPURasterizer.swift` (polygons, rectangles, lines, texels, blending, dithering);
  - `VRAM.swift` (the 1024 × 512 halfwords, allocated once at power-on).
- **VRAM is readable between frames**: `GPU.withVRAM(_:)` hands an `UnsafeBufferPointer<UInt16>` to a closure, as `PS1Bus.withRAM(_:)` does for RAM (`PS1Bus.swift:220`). Tests use it, then 8b's tools and 6b's snapshot.
- **The display's state**: GP1(05h)'s start, read with GP1(06h)–(08h)'s, for 6b to cut the picture from. Only the members 6b needs are made public, and they are named in its document.
- No change to `PS1Console`'s public interface: that is 6b's.
- **Tests**, in `tests/business/ps1/`, a new `GPUTests.swift` beside `DeviceTests.swift`. Each command is checked against pixels worked out in the test from psx-spx's rules, over GP0 words written to 0x1F801810 and over a code-built program that sends them by DMA. They cover:
  - the fill's alignment and rounding;
  - copies, overlapping ones included, and an upload read back through GPUREAD;
  - flat, shaded and textured triangles and quads, with 4-, 8- and 15-bit textures and their CLUTs;
  - rectangles of each size, and lines and polylines with their terminator;
  - the four semi-transparency modes, the mask bit set and checked, the texture window, the drawing area's clip and offset, and the dither pattern;
  - GPUSTAT's bits after E1h and E6h, GP1(10h)'s answers, and GP1(01h) in the middle of a command.

**Reference.**
- **ProjectPSX**: `Devices/GPU/GPU.cs`, `VRAM.cs`, `VRAM1555.cs` at `f4dc13aea42d`, with the line ranges above.
- **In house**: the GPU's timing and status, ported in v0.0.1 with their divergences listed in its comments (`GPU.swift`); DMA's word-at-a-time delivery (`DMA.swift:1–23`); `PS1Bus.withRAM` for the VRAM accessor.
- **Public documentation**: psx-spx's GPU chapters: VRAM, the render commands for polygons, lines and rectangles, the rendering attributes (dithering, semi-transparency, the texture window and the mask bit), the memory transfer commands, the GP1 display commands and the status register.
- **The open tests**: ps1-tests' `gpu/` folder at `f727802fead1` holds 18 tests, 12 with a `vram.png` and 4 with a `psx.log`. Its README doesn't say where the images were captured. Running them takes the user's BIOS and the release's download, so they aren't this item's guardrail (Scope note).
- **Deliberate divergences**: the decisions of 2026-11-29 below. Each is named in its file's comments as v0.0.1's GPU names its own.

**Decisions made** (dated):
- 2026-11-22: the core hands the display area's raw 15- or 24-bit rows, and the conversion happens in Metal's shader (6b's, the default, confirmed by the user): VRAM stays 16-bit for 6b to cut rows from.
- 2026-11-22: the GPU's document is written with `/istation-backlog-create-item` and takes its own v0.1.0 row ahead of 6b. Building the GPU is core work for a session that has read no GPL emulator's source (the default, confirmed by the user).
- 2026-11-29: 6b splits into three documents: this one, 8b (VRAM recorded from SwanStation and compared) and 6b itself (the picture, the VRAM snapshot and the Metal presentation). The GPU stays one item, as the R3000A's port was. The items take track 8, in the build order 8a, 8b, 6b, 5g (the user's call).
- 2026-11-29: one 16-bit VRAM: 1024 × 512 `UInt16`, which every command reads and writes, as psx-spx describes it. SwanStation's recorded state holds it the same way (8b's probe of 2026-11-29). ProjectPSX keeps two (`:21–22`):
  - a 32-bit copy everything draws into (`:435`, `:619`, `:732`, `:862`, `:894`);
  - a 16-bit copy that only uploads reach (`:330–331`), from which its 4- and 8-bit textures read their indices (`:962`, `:969`), so a texture page the GPU drew or filled reads stale.
  With one VRAM the fill writes 15-bit colour, where ProjectPSX's copy keeps 8 bits a channel (`:425`). GPUREAD reads back exactly what was written. (the default, confirmed by the user)
- 2026-11-29: dithering from psx-spx: its 4 × 4 table is applied where GP0(E1h)'s bit 9 asks: on shaded polygons and on blended textured ones. This is iStation's own code: ProjectPSX reads the bit (`:995`) and never applies it, and a dithered gradient can't match SwanStation's VRAM without it. (the default, confirmed by the user)
- 2026-11-29: GP0 decoded a word at a time: this is ProjectPSX's direct path (`:338–355`), because iStation's DMA hands words one at a time. Its span path for DMA (`:357–371`) isn't ported. (the default, confirmed by the user)
- 2026-11-29: everything else as ProjectPSX does it: this covers:
  - the edge functions and the top-left rule (`:538–547`);
  - lines' colour stepped in floating point (`:718`, `:1223–1229`);
  - the rejection of a polygon wider than 1024 or taller than 512 (`:530`);
  - texel 0 transparent (`:593`, `:839`) and the texture's blend (`:600–607`, `:843–850`);
  - the drawing-busy bits always ready (`:109–111`).
  Each changes only when 8b's comparison with SwanStation, or psx-spx, shows the hardware differs, and the change is named as a divergence. (the default, confirmed by the user)

**Open calls:** none — all answered 2026-11-29.

**Guardrail(s).**
- **The tests above.** They are hermetic: GP0 words and programs built in code, VRAM read through `withVRAM`, never a BIOS or a game.
- **Timing and the CPU stay as they were**: the CPU check against ProjectPSX (`tools/istation-run/cpu-check.sh`) still agrees on every instruction, and the existing ps1 and session suites pass unchanged.
- **The oracle**: VRAM against SwanStation's, frame by frame, is 8b's guardrail, built next on this GPU.

**Acceptance criteria:**
- [ ] Every GP0 command psx-spx lists draws or transfers into VRAM, or is a no-op where psx-spx says so. GP1's commands 00h–10h and their mirrors act. GPUSTAT's bits 0–12 and GPUREAD report as psx-spx says.
- [ ] A code-built program that fills, uploads and draws a shaded, a textured and a semi-transparent primitive by DMA leaves the VRAM its test works out, pixel for pixel.
- [ ] A code-built program drawing a screen of textured, shaded quads every frame runs faster than 60 frames a second in `istation-run`'s release build, and the rate is recorded in MILESTONES.
- [ ] Every new file names its ProjectPSX source and keeps its notice. `swift test` and the strict build pass.

**Scope note.** v0.1.0, track 8, the first item. Workable now: DMA already delivers GP0's words. 8b and 6b are gated on it, and through 6b so are 5g and the gate's picture.
- **Out of scope**: the picture, the VRAM snapshot and Metal (6b); VRAM's recording and comparison (8b); PAL's picture and pacing (6h); the GPU's state in a save state (6g's split); command timing and the busy bits, unless 8b's comparison needs them.
- **ps1-tests' GPU tests** against their `vram.png` need the user's BIOS, the release's download and a PNG reader in the tools. They are a later item, written with `/istation-backlog-create-item` if wanted.
