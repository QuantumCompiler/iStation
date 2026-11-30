# IST-8d · The boot matching SwanStation frame by frame

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🟢 Ready |
| **Fix version** | v0.1.0 |
| **Component** | The `r3000a` and `ps1` cores, run through `tools/gate/` |
| **Labels** | `boot`, `oracle`, `clean-room`, `gpu` |
| **Epic** | Track 8 · The GPU, checked against the oracle |
| **Blocked by** | — |
| **Blocks** | — |
| **Reporter** | The user: ROADMAP v0.1.0's fifth line (2026-11-14), written as a document on 2026-11-29 ("Write them") |
| **Created** | 2026-11-14 |

---

## Summary

The measure of v0.1.0's gate is "VRAM matching SwanStation's frame by frame", and the tools to measure it are ready. This item is the loop that uses them: run the boot on the user's BIOS images, find the first frame that differs, find why from psx-spx, fix it and run again, until every frame's RAM and VRAM up to the boot's end match SwanStation's or each divergence left is listed with its cause.

## Description

### User story

**As** the maintainer of iStation's PS1 core, **I want** the boot's RAM and VRAM to match SwanStation's frame by frame on my BIOS images, with each divergence fixed or listed with its cause, **so that** v0.1.0's gate is met.

### Background

ROADMAP v0.1.0's fifth line, moved there from v0.0.1's gate (the user's call, 2026-11-14), and the measure of v0.1.0's gate: "VRAM matching SwanStation's frame by frame". The tools are ready, so this item is the loop that uses them. `tools/gate/run.sh` runs the boot on the Swift console, ProjectPSX and SwanStation, and reports per frame where RAM and VRAM match (8b, Milestone AB). The loop: run the boot, find the first frame that differs, find why from psx-spx, fix it, and run again.

Its result is v0.1.0's gate together with 5g's live check.

### Evidence

1. **What the boot showed before** ([Milestone L](../../../assistant/darwin/MILESTONES.md#milestone-l--the-bios-boots), SCPH-5501):
   - the pace differed from frame 1: 3,028 non-zero bytes against SwanStation's 711;
   - RAM converged, to 1,424 differing bytes by frame 600;
   - then the Swift console's shell waited at 0x800509DC on GPUSTAT's bit 27 for a VRAM-to-CPU transfer.

   8a's GPU now answers that transfer. What the boot does since is unmeasured.
2. **What ROADMAP names for the pace:** the instruction cache and timer reads within a slice. The second shipped with 8c ([Milestone AE](../../../assistant/darwin/MILESTONES.md#milestone-ae--dma-and-timers-in-full)).
3. **The rasterizer's four known differences** from SwanStation ([Milestone AB](../../../assistant/darwin/MILESTONES.md#milestone-ab--vram-against-swanstation)): Gouraud rounding, texture-coordinate stepping, dithering against the blend, and steep lines. psx-spx doesn't settle any of them, so under 8b's decision they were listed, not fixed. This item fixes them, by the user's call of 2026-11-29: where psx-spx is silent, the GPU follows SwanStation's recorded VRAM.

## Acceptance criteria

- [ ] **Given** 8b's `drawn` program, **when** the gate runs it, **then** the four known differences are gone: the Swift console's VRAM matches SwanStation's there on every frame, each change pinned by a test and named in the code as read from the oracle's output.
- [ ] **Given** every image the gate runs, **when** the boot runs to its end, **then** each frame's RAM and VRAM up to the boot's end match SwanStation's, or each divergence left is listed with its cause and evidence in MILESTONES.
- [ ] **Given** every image, **when** it boots, **then** the BIOS reaches its shell, as in v0.0.1. `istation-run`'s boot holds Milestone L's instructions per second within 10%.
- [ ] `swift test`, the strict build and the CPU check pass.

## Constraints

- **The clean room.** Fixes come from ProjectPSX, psx-spx, iStation's own reasoning and, where psx-spx is silent, SwanStation's recorded guest-visible output ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)). SwanStation is a black box: its recorded RAM and VRAM say where the consoles differ, never how SwanStation is written, and no one opens its `.build`. This is core work: a session that has read a GPL emulator's source doesn't build it, and every subagent is told so.
- **Sony's files stay the user's.** The boot runs on the user's BIOS images, passed by path, never copied or committed, and named in reports only by size and hash.
- **Hot paths** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §4) **and the cores at `-O`** ([ADR 0027](../../../adrs/darwin/the-cores-are-optimized-in-every-build.md)). An instruction cache costs the fetch path little, measured with `istation-run`'s instructions per second against Milestone L's 164 M.
- **ProjectPSX still agrees.** Instruction by instruction where timing doesn't separate them: the CPU check, and the boot's per-instruction traces up to known gaps.

## Technical approach

| File | Change |
|---|---|
| Business, `r3000a` and `ps1` | The instruction cache (psx-spx's 4 KB, its lines and its isolation through SR and cache control), if the boot's pace needs it; each fix the loop finds, in the device it belongs to. |
| `tools/gate/` | Unchanged unless a run shows it needs to change. |
| Each module's tests | Each fix pinned by a hermetic test from psx-spx's rule, over programs built in code. |
| MILESTONES | Records the runs: the frames matched per image, the first divergence each time, and its cause. |

The instruction cache would be iStation's own code from psx-spx.

**Reference.**
- **In house:** Milestone L (the boot, 3g's measure of its end: the frame after which RAM stops changing for 60 frames); Milestone AB (8b's tools, its known gaps); `tools/gate/README.md`.
- **psx-spx:** the CPU's instruction cache, the memory control registers and the GPU chapters.
- **ProjectPSX** at `f4dc13aea42d`, whose port the fixes start from.

## Testing

- **Each fix's hermetic test.** From psx-spx's rule, over programs built in code, in its module's tests.
- **The CPU check against ProjectPSX.**
- **The runs on the user's images** (`tools/gate/run.sh`), the agent's on the paths the user names, recorded per image by size and hash.

## Open questions

| Question | Status | Answer |
|---|---|---|
| Which images does the gate run? | `[default]` | The gate's images are all of the user's 512 KB PS1 BIOS images, as v0.0.1's gate ran 23. Every frame up to the boot's end matches. Each divergence left is listed with its cause, as v0.0.1's gate listed its known gaps. |
| Is the instruction cache built? | `[default]` | The instruction cache is built only if the loop shows the pace needs it. The cache would be iStation's own code from psx-spx. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-14 | The boot's guest RAM matching SwanStation's frame by frame moved to v0.1.0's gate, and the agent makes the BIOS runs with the files the user names. | the user |
| 2026-11-29 | Written as track 8's fourth item, after 8c ("Write them"). | the user |
| 2026-11-29 | Where psx-spx is silent, the GPU follows SwanStation's recorded behaviour. This settles the four known differences (Milestone AB) by matching what SwanStation's VRAM shows, each named in the code as iStation's own reading of the oracle's guest-visible output, never of its source. It supersedes, for those cases, 8b's rule of fixing only where psx-spx agrees with SwanStation. | the user |

## Out of scope

- Discs and games (v0.2.0).
- The CD-ROM, SPU and MDEC.

## Links

- **Relates to:** [Milestone AE](../../../assistant/darwin/MILESTONES.md#milestone-ae--dma-and-timers-in-full) (8c, shipped), [Milestone L](../../../assistant/darwin/MILESTONES.md#milestone-l--the-bios-boots), [Milestone AB](../../../assistant/darwin/MILESTONES.md#milestone-ab--vram-against-swanstation), 5g's live check (v0.1.0's gate)
