# VRAM recorded from SwanStation and compared

**What / why.** ROADMAP v0.1.0's fourth line, split out of 6b on 2026-11-29. Each frame's VRAM is recorded from SwanStation, from ProjectPSX and from the Swift console, and the three are compared. This is the measure behind v0.1.0's gate, "VRAM matching SwanStation's frame by frame", and the oracle check 8a's GPU is built for.
- **Today a frame record carries guest RAM's checksum and nothing else.** The field beside it waits for v0.1.0 ([trace-formats.md](../../../reference/darwin/trace-formats.md), "Frame record"). Every writer writes 0 there:
  - `istation-run` (`tools/istation-run/Sources/main.swift:134`);
  - the Tools pane's recorder (`source/presentation/tools/Debug/Models/TraceRecording.swift:162`);
  - the oracle's frontend (`tools/swanstation-oracle/frontend.c:310`);
  - ProjectPSX's trace patch (`tools/projectpsx-trace/trace.patch:142`, "No picture or sound").
- **A probe of 2026-11-29 found where SwanStation's VRAM can be read from outside.** It ran the pinned core, unmodified, through a copy of the frontend in the scratchpad, on images built in code:
  - `retro_get_memory_size(RETRO_MEMORY_VIDEO_RAM)` returns 0: the core exposes no VRAM the way it exposes RAM.
  - `retro_serialize`, libretro's public save-state call, returns 11,534,336 bytes. On an image that fills a 64 × 64 rectangle at (128, 64) and uploads a 4 × 2 block at (512, 256) through GP0, both appear in the state uncompressed, as 1024 × 512 halfwords row by row. VRAM's first byte is at offset 2,628,772, the same after 1 frame and after 60.
  - `retro_video_refresh` gave no picture on these images: every call was a dupe, since nothing turned the display on.
- **SwanStation's GPU options, as the frontend answers them today** (each run's `--log`): `GPU_Renderer = Software`, `GPU_ResolutionScale = 1`, `GPU_TrueColor = false`, `GPU_UseThread = true` and `GPU_DisableInterlacing = true`.

**Core constraint(s).**
- **SwanStation stays a black box** ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)). It is built unmodified, and the frontend uses only libretro's public API. From the serialized state only VRAM's 1 MB is read, at an offset found from a pattern iStation's own program writes there. No other byte of the state is interpreted or kept, and nothing about the state's layout is learned from source. No one opens `.build/swanstation`, `.build/build` or the core's build log.
- **Sony's files stay the user's.** Every run here uses images and programs built in code. Runs with the user's BIOS are the user's, through `tools/gate/run.sh`: the BIOS is passed by path and named only by its size and hash.
- **Nothing here ships.** The tools live under `lib/src/darwin/tools/`. TraceKit compiles only into personal and tool builds ([ADR 0026](../../../adrs/darwin/two-build-routines-and-tracekit-compiles-only-where-it-is-wanted.md)), and the Tools recorder's change is personal-only.
- **The trace format is a contract**: the reference changes with it, in the same change, and every writer and reader agrees.

**Seam + files.**
- **The contract**: the frame record's third field becomes VRAM's checksum, FNV-1a 64 over its 1 MB: 1024 × 512 halfwords, little-endian, row by row from (0, 0). `reference/darwin/trace-formats.md` is updated. Data `tracing` (TraceKit): `FrameRecord` and `TraceDiff` name the field `vramChecksum`.
- **The Swift console**:
  - `tools/istation-run` writes the checksum from `GPU.withVRAM(_:)` (8a);
  - `run` gains `--vram-dump <file>`, as it has `--ram-dump`;
  - `frames` prints VRAM's column beside RAM's;
  - a new `vram-diff <left> <right>` compares two dumps: how many pixels differ, the first one's x and y and both values, and the rectangle bounding the differences.
- **The Tools recorder**: `session`'s `RecordingConsole` and `ps1`'s `PS1TracingConsole` gain `withVRAM(_:)` beside `withRAM(_:)` (`PS1TracingConsole.swift:66`, `ConsoleRecording.swift:52`). The Tools pane's recorder then writes the same checksum `istation-run` does.
- **ProjectPSX**: `tools/projectpsx-trace/trace.patch` passes the frame record VRAM's 16-bit pixels. It converts ProjectPSX's 32-bit copy, which is what it draws into, with its own `GetPixelBGR555` (`Devices/GPU/VRAM.cs`). Its 16-bit copy holds only uploads (8a's first call). `run.sh` gains `--vram-dump`.
- **SwanStation**: `tools/swanstation-oracle/frontend.c` calls `retro_serialize` after each frame, writes the checksum of VRAM's 1 MB at the calibrated offset, and gains `--vram-dump`. A calibration mode, run by `build.sh` after the build, runs a program the frontend builds in code (the probe's fill and upload). It finds the pattern and records the offset and the state's size in `.build/`. A run refuses to start without a calibration, and stops when the state's size differs from the calibrated one.
- **The gate**: `tools/gate/run.sh` and its `report.md`. Per source, the report gives the frames whose VRAM matches SwanStation's and the first one that doesn't. At that frame each console reruns to dump VRAM, and `vram-diff` names the first differing pixel. `frames.tsv` gains VRAM's columns.
- **Tests**:
  - `tests/data/tracing/`: the checksum of a known VRAM, and `TraceDiff` naming `vramChecksum`;
  - the recorder's existing test that its traces match `istation-run`'s, extended to VRAM;
  - the tools' own runs below, which are the agent's.

**Reference.**
- **In house**: how RAM is recorded, a checksum per frame and a dump at the end, by all three sources (Milestone K); the gate's report (Milestone L); the Tools recorder's agreement with `istation-run` (Milestone Y). The probe of 2026-11-29 is above.
- **Prior art**: libretro's public API (`libretro.h` from libretro-common at the frontend's pin): `retro_serialize_size`, `retro_serialize`, `retro_get_memory_size`. ProjectPSX's `VRAM.cs` for its pixel conversion.
- **Public documentation**: psx-spx's VRAM layout, to read a dump's pixels.

**Decisions made** (dated):
- 2026-11-14: the boot's guest RAM matching SwanStation's frame by frame moved from v0.0.1's gate to v0.1.0 (the user's call). v0.1.0's gate also asks for VRAM matching SwanStation's frame by frame (ROADMAP v0.1.0).
- 2026-11-29: placed in v0.1.0 as track 8's second item, after 8a and ahead of 6b, from 6b's split (the user's call).
- 2026-11-29: the frame record's third field becomes VRAM's checksum: the format's version stays 1, since every writer wrote 0 there. The field is renamed `vramChecksum`. The displayed picture isn't checksummed: it is cut from VRAM (6b), and SwanStation's `retro_video_refresh` hands frames in a pixel format and crop of its own choosing. (the default, confirmed by the user)
- 2026-11-29: SwanStation's VRAM read from its serialized state at a calibrated offset: `retro_serialize` runs after each frame, and only the 1 MB at the offset is read. This is the probe's finding: no memory id exposes VRAM, and LLDB on the process would need its addresses found the same way, at greater cost. (the default, confirmed by the user)
- 2026-11-29: two GPU options answered so VRAM is the hardware's: `GPU_UseThread = false`, so VRAM is drawn on the emulation's thread and complete at each frame's end. `GPU_DisableInterlacing = false`, so an interlaced mode draws field by field as the hardware does. Every other option keeps the frontend's rule (Interpreter or Software, else the first value), and the README's options paragraph says so. (the default, confirmed by the user)
- 2026-11-29: a difference found on the programs built in code is fixed or listed: where psx-spx agrees with SwanStation, the GPU (8a) is fixed in this item. Otherwise the difference is listed in MILESTONES with psx-spx's evidence, as v0.0.1's gate listed its known gaps. (the default, confirmed by the user)

**Open calls:** none — all answered 2026-11-29.

**Guardrail(s).**
- **Hermetic**: the tests above, and the recorder's agreement with `istation-run`, which is now over VRAM too.
- **The agent's runs, on programs built in code, never a Sony file.** One program fills, uploads, copies and draws flat rectangles; another draws shaded, textured, semi-transparent and dithered triangles and lines. Each draws in its first frame, then idles, so the frames line up whatever each console's timing. On the first, all three sources' VRAM checksums agree on every frame. On the second, the Swift console agrees with SwanStation, or each difference is fixed or listed per the last call. The calibration is rerun on every `build.sh`, and a changed pin or option that moves VRAM fails it loudly.
- **The user's run**: `tools/gate/run.sh` with their BIOS reports how many of the boot's frames match SwanStation's VRAM. It is the gate's measure and theirs to start.

**Acceptance criteria:**
- [ ] The three sources write VRAM's checksum in every frame record, and the reference defines it. `TraceDiff` names `vramChecksum`, and `istation-run vram-diff` names the first differing pixel.
- [ ] The oracle's calibration finds VRAM in a fresh build, and a run without one refuses to start.
- [ ] On the first program built in code, the Swift console's, ProjectPSX's and SwanStation's VRAM checksums agree on every frame for 60 frames. On the second, the Swift console agrees with SwanStation, or each difference is fixed or listed with psx-spx's evidence.
- [ ] `tools/gate/run.sh` reports VRAM per frame, with the first divergence and its pixel.
- [ ] `swift test` and the strict build pass.

**Scope note.** v0.1.0, track 8, gated on 8a.
- **The boot's VRAM matching SwanStation's frame by frame** is v0.1.0's gate, which the user runs. It also depends on the boot's timing lining up, ROADMAP v0.1.0's fifth line (the boot's guest RAM matching SwanStation's), which has no document yet.
- **Out of scope**: the picture and its checksum (6b); ps1-tests' GPU tests against their `vram.png` (8a's Scope note); audio's checksum (v0.2.0).
