# DMA and timers in full

**What / why.** ROADMAP v0.1.0's second line. The console's DMA and timers are ProjectPSX's, ported in v0.0.1 (3f), and keep its simplifications. They now set the boot's pace, which 8d must bring frame by frame to SwanStation's:
- **The timers advance once a slice.** `PS1Bus.tick(_:)` (`source/business/ps1/PS1Bus.swift:201–209`) ticks the GPU, DMA and the three counters after every slice of about 100 cycles. A guest's read of a counter inside a slice sees the slice's start. ps1-tests' `access-time` came within about a cycle of its hardware log for that reason (Milestone L). `Timers.swift:20–21` keeps ProjectPSX's counting "as it is; its author marks it for rework".
- **DMA completes at once and costs the CPU nothing.** `DMA.swift:1–23` lists what it leaves out:
  - every transfer finishes in the store that starts it, except sync mode 1, which moves its blocks a tick at a time;
  - the CPU never stalls while a channel holds the bus;
  - chopping's windows aren't modelled;
  - DICR's bus-error flag and its per-block interrupt bits aren't either.
  psx-spx gives the bus's timing per channel, among them the GPU's linked list that 8a's GPU now draws from.
- **What the boot showed** (Milestone L, 2026-11-14, SCPH-5501): the Swift console had written 3,028 non-zero bytes of RAM by frame 1 against SwanStation's 711, converging to 1,424 differing bytes of 2,097,152 by frame 600. The pace differs from the first frame.

This item brings both devices to psx-spx's timing where the boot and the gate can see it. The devices that don't exist yet are out of scope: the CD-ROM, SPU and MDEC channels keep moving their stubs' words.

**Core constraint(s).**
- **The clean room**: ported from ProjectPSX, each divergence iStation's own from psx-spx ([ADR 0013](../../../adrs/darwin/shipped-code-derives-only-from-permissive-references.md)). SwanStation is compared only through its recorded RAM and VRAM (8b's tools), never its source. This is core work: a session that has read a GPL emulator's source doesn't build it, and every subagent is told so.
- **Hot paths** ([ADR 0015](../../../adrs/darwin/a-core-is-a-cpu-module-and-a-console-module.md) §4): a counter caught up on a read costs that read, never every instruction. Concrete types, no allocation, `@exclusivity(unchecked)` stored properties.
- **The cores are optimized in every build** ([ADR 0027](../../../adrs/darwin/the-cores-are-optimized-in-every-build.md)), so a guest's bad register write is handled as the hardware does, never trapped.
- **The CPU check against ProjectPSX** (`tools/istation-run/cpu-check.sh`) keeps agreeing: its program uses neither device.

**Seam + files.**
- Business, `ps1`:
  - `Timers.swift`: a counter brought up to date on a read or write within a slice, from the cycles the slice has run so far;
  - `DMA.swift`: transfer timing, the CPU's stall while a channel holds the bus, chopping's windows, and DICR's per-block interrupts and bus-error flag, each per psx-spx;
  - `PS1Bus.swift` and `PS1Machine.swift`: the cycles so far within a slice, handed to a read or write that needs them.
- Tests in `tests/business/ps1/`: hermetic, programs built in code, the expected cycle counts worked out from psx-spx:
  - a counter read twice within a slice;
  - each clock source and sync mode;
  - a DMA transfer's stall;
  - a linked list's time;
  - chopping;
  - a per-block interrupt.

**Reference.**
- **ProjectPSX** at `f4dc13aea42d`: `Devices/TIMERS.cs` and `Devices/DMA/`, the sources of today's ports.
- **psx-spx**'s "Timers" and "DMA Channels" chapters.
- **ps1-tests** at `f727802fead1`: `timers` (with a `psx.log`) and `dma/` (`chain-looping`, `chopping`, `dpcr`, `otc-test`), runnable on the user's BIOS.
- **In house**: Milestone L's boot and `access-time` measurements; 8b's frame-by-frame RAM and VRAM comparison, `tools/gate/run.sh`.

**Decisions made** (dated):
- 2026-11-29: written as track 8's third item, ahead of 8d, which it opens (the user's call: "Write them").

**Open calls:**
- [default: a counter is caught up on every read and write, from the slice's cycles so far] The slices themselves stay, so the per-instruction cost is unchanged.
- [default: DMA charges the CPU psx-spx's transfer time] The CPU stalls for the words a channel moves, except while chopping lets it run, and a linked list costs its headers and words.
- [default: ps1-tests' `timers` and `dma` tests are optional runs] They take the user's BIOS and the release's download, so they are the user's to start, or the agent's on the paths the user gives (consumed: the user's call, 2026-11-14). Their output is compared with each test's `psx.log` where it has one.

**Guardrail(s).**
- The tests above.
- `access-time`'s RAM, I/O and scratchpad figures no worse than Milestone L's, on a run with the user's BIOS when one is made.
- The CPU check against ProjectPSX still agreeing.

**Acceptance criteria:**
- [ ] A counter read inside a slice reads its own cycle, and each clock source and sync mode counts as psx-spx says.
- [ ] A DMA transfer stalls the CPU for psx-spx's time, chopping lets it run in its windows, and DICR's per-block bits and bus-error flag act.
- [ ] The CPU check agrees with ProjectPSX. `swift test` and the strict build pass.

**Scope note.** v0.1.0, track 8. Workable now. 8d is gated on it. Out of scope: the CD-ROM's, SPU's and MDEC's transfers (v0.2.0) and the instruction cache (8d).
