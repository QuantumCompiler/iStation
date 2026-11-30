# IST-8c · DMA and timers in full

| Field | Value |
|---|---|
| **Type** | ✨ Feature |
| **Project** | iStation: the Apple apps |
| **Status** | 🟢 Ready |
| **Fix version** | v0.1.0 |
| **Component** | Business `ps1`: `Timers`, `DMA`, `PS1Bus`, `PS1Machine` |
| **Labels** | `ps1-core`, `timing`, `dma`, `timers` |
| **Epic** | Track 8 · The GPU, checked against the oracle |
| **Blocked by** | — |
| **Blocks** | [IST-8d](the-boot-against-swanstation.md) |
| **Reporter** | the user ("Write them", 2026-11-29), from ROADMAP v0.1.0's second line |
| **Created** | 2026-11-14 |

---

## Summary

The console's DMA and timers are ProjectPSX's ports and keep its simplifications: counters advance once a slice, and DMA completes at once and costs the CPU nothing. This item brings both devices to psx-spx's timing where the boot and the gate can see it, so 8d can bring the boot's pace frame by frame to SwanStation's.

## Description

### User story

**As** the contributor bringing the boot to SwanStation's pace (8d), **I want** the timers and DMA to keep psx-spx's timing within a slice, **so that** 8d can bring the boot's pace frame by frame to SwanStation's.

### Background

ROADMAP v0.1.0's second line. The console's DMA and timers are ProjectPSX's, ported in v0.0.1 (3f), and keep its simplifications. They now set the boot's pace, which 8d must bring frame by frame to SwanStation's. psx-spx gives the bus's timing per channel, among them the GPU's linked list that 8a's GPU now draws from.

The devices that don't exist yet are out of scope: the CD-ROM, SPU and MDEC channels keep moving their stubs' words.

### Evidence

1. **The timers advance once a slice.** `PS1Bus.tick(_:)` (`source/business/ps1/PS1Bus.swift:201–209`) ticks the GPU, DMA and the three counters after every slice of about 100 cycles. A guest's read of a counter inside a slice sees the slice's start. ps1-tests' `access-time` came within about a cycle of its hardware log for that reason (Milestone L). `Timers.swift:20–21` keeps ProjectPSX's counting "as it is; its author marks it for rework".
2. **DMA completes at once and costs the CPU nothing.** `DMA.swift:1–23` lists what it leaves out:
   - every transfer finishes in the store that starts it, except sync mode 1, which moves its blocks a tick at a time;
   - the CPU never stalls while a channel holds the bus;
   - chopping's windows aren't modelled;
   - DICR's bus-error flag and its per-block interrupt bits aren't either.
3. **What the boot showed** (Milestone L, 2026-11-14, SCPH-5501): the Swift console had written 3,028 non-zero bytes of RAM by frame 1 against SwanStation's 711, converging to 1,424 differing bytes of 2,097,152 by frame 600. The pace differs from the first frame.

## Acceptance criteria

- [ ] **Given** a program built in code, **when** it reads a counter inside a slice, **then** it reads its own cycle, and each clock source and sync mode counts as psx-spx says.
- [ ] **Given** a DMA transfer, **when** it runs, **then** it stalls the CPU for psx-spx's time, chopping lets the CPU run in its windows, and DICR's per-block bits and bus-error flag act.
- [ ] The CPU check agrees with ProjectPSX. `swift test` and the strict build pass.

## Constraints

- **The clean room.** Ported from ProjectPSX, each divergence iStation's own from psx-spx ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)). SwanStation is compared only through its recorded RAM and VRAM (8b's tools), never its source. This is core work: a session that has read a GPL emulator's source doesn't build it, and every subagent is told so.
- **Hot paths.** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §4) A counter caught up on a read costs that read, never every instruction. Concrete types, no allocation, `@exclusivity(unchecked)` stored properties.
- **The cores are optimized in every build.** ([ADR 0027](../../../adrs/darwin/the-cores-are-optimized-in-every-build.md)) So a guest's bad register write is handled as the hardware does, never trapped.
- **The CPU check against ProjectPSX keeps agreeing.** `tools/istation-run/cpu-check.sh`: its program uses neither device.

## Technical approach

Paths in Business, `ps1`.

| File | Change |
|---|---|
| `Timers.swift` | A counter brought up to date on a read or write within a slice, from the cycles the slice has run so far. |
| `DMA.swift` | Transfer timing, the CPU's stall while a channel holds the bus, chopping's windows, and DICR's per-block interrupts and bus-error flag, each per psx-spx. |
| `PS1Bus.swift`, `PS1Machine.swift` | The cycles so far within a slice, handed to a read or write that needs them. |

Tests in `tests/business/ps1/`: hermetic, programs built in code, the expected cycle counts worked out from psx-spx (listed under Testing).

**Reference.**
- **ProjectPSX** at `f4dc13aea42d`: `Devices/TIMERS.cs` and `Devices/DMA/`, the sources of today's ports.
- **psx-spx**'s "Timers" and "DMA Channels" chapters.
- **ps1-tests** at `f727802fead1`: `timers` (with a `psx.log`) and `dma/` (`chain-looping`, `chopping`, `dpcr`, `otc-test`), runnable on the user's BIOS.
- **In house**: Milestone L's boot and `access-time` measurements; 8b's frame-by-frame RAM and VRAM comparison, `tools/gate/run.sh`.

## Testing

Hermetic: programs built in code, the expected cycle counts worked out from psx-spx, in `tests/business/ps1/`.

- **A counter read twice within a slice.**
- **Each clock source and sync mode.**
- **A DMA transfer's stall.**
- **A linked list's time.**
- **Chopping.**
- **A per-block interrupt.**
- **`access-time`.** Its RAM, I/O and scratchpad figures no worse than Milestone L's, on a run with the user's BIOS when one is made.
- **The CPU check against ProjectPSX** (`tools/istation-run/cpu-check.sh`) still agreeing.

## Open questions

| Question | Status | Answer |
|---|---|---|
| When is a counter caught up? | `[default]` | A counter is caught up on every read and write, from the slice's cycles so far. The slices themselves stay, so the per-instruction cost is unchanged. |
| What does DMA charge the CPU? | `[default]` | DMA charges the CPU psx-spx's transfer time. The CPU stalls for the words a channel moves, except while chopping lets it run, and a linked list costs its headers and words. |
| Are ps1-tests' `timers` and `dma` tests required runs? | `[default]` | ps1-tests' `timers` and `dma` tests are optional runs. They take the user's BIOS and the release's download, so they are the user's to start, or the agent's on the paths the user gives (consumed: the user's call, 2026-11-14). Their output is compared with each test's `psx.log` where it has one. |

## Decision log

| Date | Decision | Whose call |
|---|---|---|
| 2026-11-29 | Written as track 8's third item, ahead of 8d, which it opens ("Write them"). | the user |

## Out of scope

- The CD-ROM's, SPU's and MDEC's transfers (v0.2.0); their channels keep moving their stubs' words.
- The instruction cache (8d).

## Links

- **Blocks:** [IST-8d · The boot matching SwanStation frame by frame](the-boot-against-swanstation.md)
- **Relates to:** 8a (the GPU, whose linked list DMA feeds) and 8b (the frame-by-frame RAM and VRAM comparison).
