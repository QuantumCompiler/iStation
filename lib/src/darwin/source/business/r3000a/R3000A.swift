// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2019 Pedro Cortés
// SPDX-FileCopyrightText: 2026 iStation contributors
// Ported from BluestormDNA/ProjectPSX/ProjectPSX/Core/CPU.cs — Copyright (c) 2019 Pedro Cortés

/// The R3000A: the PS1's CPU, and the PS2's I/O processor, as an interpreter.
///
/// Ported from ProjectPSX's `CPU.cs` (pinned at `f4dc13aea42d`): its pipeline of fetch, execute,
/// the load-delay slot and write-back; its branch-delay bookkeeping; its COP0. Generic over the bus,
/// coprocessor 2 and tracer it is given, all specialized into the hot path (ADR 0015). Where
/// ProjectPSX and psx-spx disagree, psx-spx decides and the difference is noted beside the code.
/// Where psx-spx is silent, 8d's readings of SwanStation's recorded RAM (2026-11-30) decide, each noted
/// beside the code: an exception costs the wait states of the fetch it throws away (`raise`); CAUSE's
/// bits 28–29 hold the opcode's bits 26–27 for every exception, an interrupt's those of the instruction
/// it precedes (`raise`, `handleInterrupts`); MFC0 reads CAUSE's bit 10 as the interrupt line is then;
/// and an isolated store reaches the bus's cache (`heldBack`). ProjectPSX does none of these.
public final class R3000A<Bus: R3000ABus, Cop2: Coprocessor2, Tracer: R3000ATracer> {
    public let bus: Bus

    // Every stored `var` is `@exclusivity(unchecked)`: a class's stored properties otherwise get a
    // dynamic exclusivity check on each access, wherever the inlined hot path lands, and in the spike's
    // loop those cost 15× (18 M instructions/s against 256 M). The CPU is driven from one thread.
    @exclusivity(unchecked) public var cop2: Cop2
    @exclusivity(unchecked) public var tracer: Tracer

    /// The address of the next instruction to fetch.
    @exclusivity(unchecked) public var pc: UInt32 = 0xBFC0_0000
    /// The address after it: where a branch writes its target, so the delay slot still runs.
    @exclusivity(unchecked) public var nextPC: UInt32 = 0xBFC0_0004
    @exclusivity(unchecked) public var hi: UInt32 = 0
    @exclusivity(unchecked) public var lo: UInt32 = 0
    /// Cycles taken so far, by the bus's fetch timings.
    @exclusivity(unchecked) public var cycles: UInt64 = 0
    /// An exception's wasted fetch (`raise`), added to the next instruction's cycles: an interrupt's,
    /// taken between instructions, waits here for the instruction after it, which the console's run
    /// loop counts in before running it.
    @exclusivity(unchecked) @usableFromInline var exceptionCycles = 0
    /// `exceptionCycles`, for the console's run loop.
    @inlinable public var pendingExceptionCycles: Int { exceptionCycles }

    @usableFromInline let gpr: UnsafeMutablePointer<UInt32>
    @usableFromInline let cop0: UnsafeMutablePointer<UInt32>
    /// The address of the instruction executing now.
    @exclusivity(unchecked) @usableFromInline var currentPC: UInt32 = 0
    @exclusivity(unchecked) @usableFromInline var word: UInt32 = 0
    @exclusivity(unchecked) @usableFromInline var isBranch = false
    @exclusivity(unchecked) @usableFromInline var isDelaySlot = false
    @exclusivity(unchecked) @usableFromInline var tookBranch = false
    @exclusivity(unchecked) @usableFromInline var delaySlotTookBranch = false
    /// SR bit 16 (IsC): loads and stores go to the cache, not to memory. It starts clear, as SR reads 0
    /// at power-on (psx-spx); ProjectPSX's `dontIsolateCache` starts false, so its byte, halfword and
    /// word loads and stores (LB, LBU, LH, LHU, LW, SB, SH, SW) are ignored until SR is first written.
    /// Its LWL, LWR, SWL, SWR, LWC2 and SWC2 never test it.
    @exclusivity(unchecked) @usableFromInline var cacheIsolated = false
    /// The address bits a fetch must have clear: the alignment bits, and in user mode bit 31 too, as
    /// psx-spx makes an address outside KUSEG an address error there. ProjectPSX has no user mode.
    @exclusivity(unchecked) @usableFromInline var fetchMask: UInt32 = 0x3
    /// The cache is isolated or the CPU is in user mode: a load or store tests this one Bool, as it
    /// tested isolation alone, and only then which (`heldBack`), so kernel mode pays nothing more.
    @exclusivity(unchecked) @usableFromInline var accessGuarded = false
    /// The last value MFC0 read from a real COP0 register: what a garbage register, 16–31, reads.
    @exclusivity(unchecked) @usableFromInline var lastCOP0Read: UInt32 = 0
    @exclusivity(unchecked) @usableFromInline var writeBack = Pending()
    @exclusivity(unchecked) @usableFromInline var memoryLoad = Pending()
    @exclusivity(unchecked) @usableFromInline var delayedLoad = Pending()

    /// A register write waiting for its pipeline stage.
    @usableFromInline
    struct Pending {
        @usableFromInline var register: UInt32 = 0
        @usableFromInline var value: UInt32 = 0
        @inlinable init() {}
    }

    public init(bus: Bus, cop2: Cop2, tracer: Tracer) {
        self.bus = bus
        self.cop2 = cop2
        self.tracer = tracer
        gpr = .allocate(capacity: 32)
        gpr.initialize(repeating: 0, count: 32)
        cop0 = .allocate(capacity: 16)
        cop0.initialize(repeating: 0, count: 16)
        cop0[COP0Register.prid] = 0x2
    }

    deinit {
        gpr.deallocate()
        cop0.deallocate()
    }

    // MARK: - State

    /// General register `index` (0–31); r0 always reads 0.
    public func register(_ index: Int) -> UInt32 { gpr[index] }

    /// Sets a general register directly, outside the pipeline — for loaders and tests.
    public func setRegister(_ index: Int, _ value: UInt32) {
        if index != 0 { gpr[index] = value }
    }

    /// COP0 register `index` (0–15).
    public func cop0Register(_ index: Int) -> UInt32 { cop0[index] }

    /// Sets a COP0 register directly — for loaders and tests. SR's cache-isolation and user-mode bits
    /// take effect.
    public func setCOP0Register(_ index: Int, _ value: UInt32) {
        cop0[index] = value
        if index == COP0Register.sr { statusChanged() }
    }

    /// Lands the load still in its delay slot now, as if the next instruction had run: for a loader
    /// that sets registers between instructions, so a pending load can't overwrite them afterwards.
    public func settlePendingLoad() {
        gpr[Int(memoryLoad.register)] = memoryLoad.value
        gpr[0] = 0
        memoryLoad = Pending()
        delayedLoad = Pending()
    }

    /// Starts executing at `address`, as after a jump with no delay slot.
    public func jump(to address: UInt32) {
        pc = address
        nextPC = address &+ 4
        isBranch = false
        tookBranch = false
    }

    // MARK: - Running

    /// Executes one instruction and returns the cycles its fetch took.
    @inlinable
    @discardableResult
    public func step() -> Int {
        currentPC = pc
        pc = nextPC
        nextPC &+= 4
        isDelaySlot = isBranch
        delaySlotTookBranch = tookBranch
        isBranch = false
        tookBranch = false

        var fetchCycles = 1
        if currentPC & fetchMask != 0 {
            // ProjectPSX checks alignment only with CPU_EXCEPTIONS defined; psx-spx: a misaligned fetch
            // is always an address error, and so is one outside KUSEG in user mode.
            word = 0
            cop0[COP0Register.badVaddr] = currentPC
            raise(.addressErrorLoad)
        } else {
            do {
                let fetch = try bus.fetch(currentPC)
                word = fetch.word
                fetchCycles = fetch.cycles
                if word != 0 { execute(word) }
            } catch {
                // ProjectPSX has no bus errors; psx-spx: an instruction fetch from nothing raises IBE.
                word = 0
                raise(.busErrorInstruction)
            }
        }
        memoryAccess()
        registerWriteBack()
        fetchCycles &+= exceptionCycles
        exceptionCycles = 0
        cycles &+= UInt64(fetchCycles)

        if Tracer.isEnabled {
            tracer.retired(RetiredInstruction(
                pc: currentPC, word: word, cycles: cycles, gpr: UnsafePointer(gpr), hi: hi, lo: lo,
                sr: cop0[COP0Register.sr], cause: cop0[COP0Register.cause], epc: cop0[COP0Register.epc]
            ))
        }
        return fetchCycles
    }

    /// Raises the interrupt exception when the interrupt controller's line is up and SR enables it.
    /// The console calls this between instructions, as ProjectPSX's run loop does.
    @inlinable
    public func handleInterrupts() {
        // ProjectPSX's quirk, kept: an interrupt waits while the next instruction is a COP2 one, so
        // the GTE command isn't lost (its comment names Crash Bandicoot's intro).
        // A peek, not a fetch: ProjectPSX reads RAM or the BIOS directly, and a look-ahead must neither
        // cost cycles nor touch a device.
        let next = bus.peek32(pc) ?? 0
        if next >> 26 == 0x12 { return }

        if bus.interruptPending {
            cop0[COP0Register.cause] |= 0x400
        } else {
            cop0[COP0Register.cause] &= ~UInt32(0x400)
        }
        let enabled = cop0[COP0Register.sr] & 0x1 == 1
        let mask = (cop0[COP0Register.sr] >> 8) & 0xFF
        let pending = (cop0[COP0Register.cause] >> 8) & 0xFF
        if enabled && mask & pending != 0 {
            // CAUSE's bits 28-29: for an interrupt, SwanStation's recorded RAM shows the opcode bits 26-27
            // of the instruction it comes before (8d, 2026-11-30); `raise` gives the rest. ProjectPSX
            // leaves them 0.
            raise(.interrupt, coprocessor: next >> 26 & 0x3)
        }
    }

    // MARK: - The pipeline

    @inlinable
    func memoryAccess() {
        // A load delay on the same register as the load before it is lost (ProjectPSX: amidog's tests).
        if delayedLoad.register != memoryLoad.register {
            gpr[Int(memoryLoad.register)] = memoryLoad.value
        }
        memoryLoad = delayedLoad
        delayedLoad.register = 0
    }

    @inlinable
    func registerWriteBack() {
        gpr[Int(writeBack.register)] = writeBack.value
        writeBack.register = 0
        gpr[0] = 0
    }

    @inlinable
    func setGPR(_ register: UInt32, _ value: UInt32) {
        writeBack.register = register
        writeBack.value = value
    }

    @inlinable
    func loadDelayed(_ register: UInt32, _ value: UInt32) {
        delayedLoad.register = register
        delayedLoad.value = value
    }

    @inlinable
    func reg(_ index: UInt32) -> UInt32 { gpr[Int(index)] }

    /// Caches what SR decides for every fetch, load and store: cache isolation and user mode.
    @inlinable
    func statusChanged() {
        cacheIsolated = cop0[COP0Register.sr] & 0x1_0000 != 0
        fetchMask = userMode ? 0x8000_0003 : 0x3
        accessGuarded = cacheIsolated || userMode
    }

    // MARK: - Exceptions

    /// Enters an exception: pushes SR's mode bits, records CAUSE and EPC (and, in a delay slot,
    /// BD, BT and the jump destination), and jumps to the vector.
    ///
    /// CAUSE's bits 28–29 (CE) are `coprocessor`, by default the current instruction's opcode bits
    /// 26–27 (0 for a fetch that failed). psx-spx gives CE only for Coprocessor Unusable — "the
    /// coprocessor number if the exception occurred because of a coprocessor instruction for a
    /// coprocessor which wasn't enabled in SR" — which is those bits for COPn, LWCn and SWCn; for every
    /// other exception it is silent, and SwanStation's recorded RAM shows an interrupt reporting the
    /// opcode bits of the instruction it precedes (8d, 2026-11-30), so every exception reports its
    /// instruction's: an LW's address or bus error 3, as its opcode is 23h.
    @inlinable
    func raise(_ code: ExceptionCode, coprocessor: UInt32? = nil) {
        // The instruction fetched after the one stopped — or, for an interrupt, the one it comes before —
        // is thrown away, its wait states spent. Evidenced for SYSCALL and BREAK only: SwanStation's
        // recorded RAM shows either costing that fetch's wait states more than its own (8d, 2026-11-30:
        // 24 cycles from the BIOS, 6 from uncached RAM, none from the cache). Charged to every exception,
        // interrupts included, by extrapolation. ProjectPSX charges an exception nothing.
        exceptionCycles &+= bus.prefetchWaitCycles(pc)
        let coprocessor = coprocessor ?? Self.id(word)
        let mode = cop0[COP0Register.sr] & 0x3F
        cop0[COP0Register.sr] = (cop0[COP0Register.sr] & ~UInt32(0x3F)) | ((mode << 2) & 0x3F)
        // The push clears KUc: the handler runs in kernel mode.
        fetchMask = 0x3
        accessGuarded = cacheIsolated

        let oldCause = cop0[COP0Register.cause] & 0xFF00
        cop0[COP0Register.cause] = code.rawValue << 2 | oldCause | coprocessor << 28

        if code == .interrupt {
            cop0[COP0Register.epc] = pc
            // ProjectPSX: an interrupt is taken between instructions, so "in a delay slot" means
            // the instruction just executed was a branch.
            isDelaySlot = isBranch
            delaySlotTookBranch = tookBranch
        } else {
            cop0[COP0Register.epc] = currentPC
        }

        if isDelaySlot {
            cop0[COP0Register.epc] &-= 4
            cop0[COP0Register.cause] |= 1 << 31
            // TAR: where the branch goes on (psx-spx: its destination). In the delay slot that is pc;
            // between instructions, just after the branch, it is nextPC, where ProjectPSX writes pc.
            cop0[COP0Register.jumpDestination] = code == .interrupt ? nextPC : pc
            if delaySlotTookBranch { cop0[COP0Register.cause] |= 1 << 30 }
        }
        // Nothing at the vector is in a delay slot. ProjectPSX leaves the flags of a branch an
        // interrupt followed, so the handler's first instruction faulting would report BD.
        isBranch = false
        tookBranch = false

        // psx-spx: SR's BEV (bit 22) selects the vector. ProjectPSX writes `SR & 0x400000 >> 22`,
        // which C# parses as `SR & 1` and so always vectors to RAM.
        pc = cop0[COP0Register.sr] & 0x40_0000 != 0 ? 0xBFC0_0180 : 0x8000_0080
        nextPC = pc &+ 4
    }

    /// True when SR's CU2 bit (30) lets COP2 instructions run.
    @inlinable
    var cop2Usable: Bool { Cop2.isInstalled && cop0[COP0Register.sr] & 0x4000_0000 != 0 }

    /// True in user mode: SR's KUc (bit 1). ProjectPSX has no user mode.
    @inlinable
    var userMode: Bool { cop0[COP0Register.sr] & 0x2 != 0 }

    /// False in user mode without SR's CU0 (bit 28), where psx-spx makes COP0's registers and RFE raise
    /// Coprocessor Unusable.
    @inlinable
    var cop0Usable: Bool { cop0[COP0Register.sr] & 0x1000_0002 != 0x2 }
}
