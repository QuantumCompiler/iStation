# The boot matching SwanStation frame by frame

**What / why.** ROADMAP v0.1.0's fifth line, moved there from v0.0.1's gate (the user's call, 2026-11-14), and the measure of v0.1.0's gate: "VRAM matching SwanStation's frame by frame". The tools are ready, so this item is the loop that uses them. `tools/gate/run.sh` runs the boot on the Swift console, ProjectPSX and SwanStation, and reports per frame where RAM and VRAM match (8b, Milestone AB). The loop: run the boot, find the first frame that differs, find why from psx-spx, fix it, and run again.
- **What the boot showed before** (Milestone L, SCPH-5501):
  - the pace differed from frame 1: 3,028 non-zero bytes against SwanStation's 711;
  - RAM converged, to 1,424 differing bytes by frame 600;
  - then the Swift console's shell waited at 0x800509DC on GPUSTAT's bit 27 for a VRAM-to-CPU transfer.
  8a's GPU now answers that transfer. What the boot does since is unmeasured.
- **What ROADMAP names for the pace**: the instruction cache and timer reads within a slice. The second is 8c's.
- **The rasterizer's four known differences** from SwanStation (Milestone AB): Gouraud rounding, texture-coordinate stepping, dithering against the blend, and steep lines. psx-spx doesn't settle any of them, so under 8b's decision they were listed, not fixed. This item fixes them, by the user's call of 2026-11-29: where psx-spx is silent, the GPU follows SwanStation's recorded VRAM.

**Core constraint(s).**
- **The clean room**: fixes come from ProjectPSX, psx-spx, iStation's own reasoning and, where psx-spx is silent, SwanStation's recorded guest-visible output ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)). SwanStation is a black box: its recorded RAM and VRAM say where the consoles differ, never how SwanStation is written, and no one opens its `.build`. This is core work: a session that has read a GPL emulator's source doesn't build it, and every subagent is told so.
- **Sony's files stay the user's**: the boot runs on the user's BIOS images, passed by path, never copied or committed, and named in reports only by size and hash.
- **Hot paths** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §4) and the cores at `-O` ([ADR 0027](../../../adrs/darwin/the-cores-are-optimized-in-every-build.md)). An instruction cache costs the fetch path little, measured with `istation-run`'s instructions per second against Milestone L's 164 M.
- **ProjectPSX still agrees** instruction by instruction where timing doesn't separate them: the CPU check, and the boot's per-instruction traces up to known gaps.

**Seam + files.**
- Business, `r3000a` and `ps1`: the instruction cache (psx-spx's 4 KB, its lines and its isolation through SR and cache control), if the boot's pace needs it; each fix the loop finds, in the device it belongs to.
- `tools/gate/`: unchanged unless a run shows it needs to change.
- Tests: each fix pinned by a hermetic test from psx-spx's rule, over programs built in code, in its module's tests.
- MILESTONES records the runs: the frames matched per image, the first divergence each time, and its cause.

**Reference.**
- **In house**: Milestone L (the boot, 3g's measure of its end: the frame after which RAM stops changing for 60 frames); Milestone AB (8b's tools, its known gaps); `tools/gate/README.md`.
- **psx-spx**: the CPU's instruction cache, the memory control registers and the GPU chapters.
- **ProjectPSX** at `f4dc13aea42d`, whose port the fixes start from.

**Decisions made** (dated):
- 2026-11-14: the boot's guest RAM matching SwanStation's frame by frame moved to v0.1.0's gate, and the agent makes the BIOS runs with the files the user names (the user's calls).
- 2026-11-29: written as track 8's fourth item, after 8c (the user's call: "Write them").
- 2026-11-29: where psx-spx is silent, the GPU follows SwanStation's recorded behaviour. This settles the four known differences (Milestone AB) by matching what SwanStation's VRAM shows, each named in the code as iStation's own reading of the oracle's guest-visible output, never of its source. It supersedes, for those cases, 8b's rule of fixing only where psx-spx agrees with SwanStation (the user's call).

**Open calls:**
- [default: the gate's images are all of the user's 512 KB PS1 BIOS images, as v0.0.1's gate ran 23] Every frame up to the boot's end matches. Each divergence left is listed with its cause, as v0.0.1's gate listed its known gaps.
- [default: the instruction cache is built only if the loop shows the pace needs it] The cache would be iStation's own code from psx-spx.

**Guardrail(s).**
- Each fix's hermetic test.
- The CPU check against ProjectPSX.
- The runs on the user's images (`tools/gate/run.sh`), the agent's on the paths the user names, recorded per image by size and hash.

**Acceptance criteria:**
- [ ] The four known differences on 8b's `drawn` program are gone: the Swift console's VRAM matches SwanStation's there on every frame, each change pinned by a test and named in the code as read from the oracle's output.
- [ ] On every image the gate runs, each frame's RAM and VRAM up to the boot's end match SwanStation's, or each divergence left is listed with its cause and evidence in MILESTONES.
- [ ] The BIOS reaches its shell on every image, as in v0.0.1. `istation-run`'s boot holds Milestone L's instructions per second within 10%.
- [ ] `swift test`, the strict build and the CPU check pass.

**Scope note.** v0.1.0, track 8, gated on 8c. Its result is v0.1.0's gate together with 5g's live check. Out of scope: discs and games (v0.2.0); the CD-ROM, SPU and MDEC.
