// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessR3000A
import SupportMIPS
import Testing

/// The console's timing as 8d read it from SwanStation's recorded RAM (2026-11-30), where psx-spx gives
/// no rule, and from psx-spx where it does: instruction fetches and the instruction cache, the frame's
/// end at the vertical blank, and the interrupt taken an instruction later.
@Suite struct BootTimingTests {
    @Test func aFetchTakesItsRegionsTimeAndTheCacheFillsFromTheMissedWord() throws {
        let bus = makeMachine().bus
        try bus.store32(0xFFFE_0130, biosCacheControl) // IS1: the instruction cache enabled
        // Uncached: the BIOS's word access time, psx-spx's formula over its delay register (25), and
        // RAM's 6-cycle access with the fetch's own (psx-spx: "Main RAM (which has 6 cycle access time)").
        #expect(try bus.fetch(0xBFC0_0000).cycles == 25)
        #expect(try bus.fetch(0xA000_1000).cycles == 7)
        // Cached (KSEG0 and KUSEG): a miss fills the line from the missed word to its end, a cycle a
        // word, then the fetch's own; each word of a line valid on its own.
        #expect(try bus.fetch(0x8000_1000).cycles == 5) // word 0: four words
        #expect(try bus.fetch(0x8000_1004).cycles == 1)
        #expect(try bus.fetch(0x8000_100C).cycles == 1)
        #expect(try bus.fetch(0x8000_1018).cycles == 3) // word 2 of the next line: two words
        #expect(try bus.fetch(0x8000_1014).cycles == 4) // word 1, not yet filled: three words
        #expect(try bus.fetch(0x8000_1018).cycles == 1)
        #expect(try bus.fetch(0x0000_1000).cycles == 1) // KUSEG, the same line
        // Another address on the same line, 4 KB on, replaces it.
        #expect(try bus.fetch(0x8000_2000).cycles == 5)
        #expect(try bus.fetch(0x8000_1000).cycles == 5)
        // KSEG1 never touches the cache.
        #expect(try bus.fetch(0xA000_1000).cycles == 7)
        #expect(try bus.fetch(0x8000_1000).cycles == 1)
        // What an exception throws away: the next fetch's wait states (SwanStation's recorded RAM: 24
        // from the BIOS, 6 from uncached RAM, none from the cache, whose line it fills).
        #expect(bus.prefetchWaitCycles(0xBFC0_0000) == 24)
        #expect(bus.prefetchWaitCycles(0xA000_1000) == 6)
        #expect(bus.prefetchWaitCycles(0x8000_3000) == 4)
        #expect(try bus.fetch(0x8000_3000).cycles == 1)
        // A cached prefetch from the BIOS fills its line too, each word the BIOS's 25 cycles.
        #expect(bus.prefetchWaitCycles(0x9FC0_0000) == 4 * 25)
        #expect(try bus.fetch(0x9FC0_0000).cycles == 1)
        #expect(try bus.fetch(0x9FC0_000C).cycles == 1)
    }

    @Test func theInstructionCacheIsUsedOnlyWhileCacheControlsIS1IsSet() throws {
        // psx-spx: cache control's bit 11, IS1, "Enable instruction cache"; it is 0 at power-on. Clear,
        // a fetch through KUSEG or KSEG0 takes the uncached time, and fills nothing.
        let bus = makeMachine().bus
        #expect(try bus.fetch(0x8000_1000).cycles == 7)
        #expect(try bus.fetch(0x8000_1000).cycles == 7)
        #expect(try bus.fetch(0x0000_1004).cycles == 7)
        #expect(try bus.fetch(0x9FC0_0000).cycles == 25)
        #expect(bus.prefetchWaitCycles(0x8000_1000) == 6)
        try bus.store32(0xFFFE_0130, 0x800)
        #expect(try bus.fetch(0x8000_1000).cycles == 5) // nothing was filled
        #expect(try bus.fetch(0x8000_1000).cycles == 1)
        try bus.store32(0xFFFE_0130, 0)
        #expect(try bus.fetch(0x8000_1000).cycles == 7)
        try bus.store32(0xFFFE_0130, 0x800)
        #expect(try bus.fetch(0x8000_1000).cycles == 1) // the tags outlast the cache's being off
    }

    @Test func anIsolatedStoreWritesATagWithTAGAndInvalidatesItsLineWithout() throws {
        // A program in the BIOS isolates the cache and stores, as the BIOS's flush does. psx-spx: with
        // TAG set, "tag = (data AND 0Fh) OR (offset AND FFFFF000h)", the data's low 4 bits the words'
        // valid bits; without it the store goes to the line's code words, which SwanStation's recorded
        // RAM shows leaving the line missing (8d, 2026-11-30).
        let program: [UInt32] = [
            MIPS.lui(t0, 0xFFFE), MIPS.ori(t1, zero, 0x804), MIPS.sw(t1, 0x130, t0), // TAG and IS1
            MIPS.lui(t2, 1), MIPS.mtc0(t2, UInt32(COP0Register.sr)), // isolate the cache
            MIPS.ori(t3, zero, 0x35), MIPS.sw(t3, 0x1010, zero), // line 01h's tag: 1010h's page, words 0 and 2
            MIPS.sw(zero, 0x3000, zero), // the BIOS's flush: 0 at line 00h's base
            MIPS.mtc0(zero, UInt32(COP0Register.sr)), // cache control is set unisolated, as the BIOS does
            MIPS.ori(t1, zero, 0x800), MIPS.sw(t1, 0x130, t0), // IS1 alone
            MIPS.mtc0(t2, UInt32(COP0Register.sr)),
            MIPS.sw(t3, 0x2028, zero), // a code word of line 02h
            MIPS.mtc0(zero, UInt32(COP0Register.sr)),
        ] + halt
        let machine = makeMachine(bios: makeBIOS(program))
        let bus = machine.bus
        try bus.store32(0xFFFE_0130, 0x800) // IS1, for the fills
        for line: UInt32 in [0x8000_1010, 0x8000_3000, 0x8000_2020] { _ = try bus.fetch(line) } // filled
        #expect(try bus.fetch(0x8000_1014).cycles == 1)
        for _ in 0..<10 { machine.runSlice() }
        #expect(try bus.load32(0x8000_1010) == 0) // memory never saw the stores
        #expect(try bus.fetch(0x8000_1010).cycles == 1) // valid
        #expect(try bus.fetch(0x8000_1018).cycles == 1) // valid
        #expect(try bus.fetch(0x8000_1014).cycles == 4) // not valid: words 1 to 3 filled
        #expect(try bus.fetch(0x8000_3000).cycles == 5) // flushed
        #expect(try bus.fetch(0x8000_2020).cycles == 5) // invalidated
        #expect(try bus.fetch(0x8000_2020).cycles == 1)
    }

    @Test func theFrameEndsAtTheVerticalBlanksCycleAfterTheLastFetchWhoseWaitEndsByThen() throws {
        // A BIOS looping in ROM, 25 cycles an instruction. SwanStation's recorded RAM, over loops of
        // stores with Y2 at 46 places: the frame ends at the blank's cycle, rounded up, after the last
        // instruction whose fetch's 24 wait states end by then; that instruction's own cycle may pass it.
        let machine = try PS1Machine(bios: makeBIOS(), tracer: CountingTracer())
        machine.runFrame()
        let blank = Self.firstBlank
        #expect(machine.cycles == UInt64(blank))
        #expect(machine.cpu.tracer.count == (blank - 24) / 25 + 1)
    }

    /// The system-clock cycle of the first field's vertical blank, at line 255, rounded up.
    static let firstBlank = (255 * 3413 * 451_584 + 715_908) / 715_909

    @Test func anInterruptTakenJustBeforeTheVerticalBlankCountsItsThrownAwayFetchInTheFrame() throws {
        // Timer 2's interrupt, at the system clock / 8, lands at each of the last 240 cycles before the
        // first vertical blank, at line 256, in turn. Taken after a slice's first instruction, its
        // thrown-away fetch (24 cycles from the BIOS) is the vector's first instruction's: the frame must
        // end at the blank's cycle, or a cycle past it (`theFrameEndsAtTheVerticalBlanksCycle…`), the
        // vector's instruction left for the next frame when its wait states would pass the blank. The
        // BIOS's slices are 100 cycles exactly, so the blank's slice has 34 cycles before it: room for
        // the slice's first instruction (25), not for the vector's after it (5 and the 24 thrown away).
        let blank = (256 * 3413 * 451_584 + 715_908) / 715_909
        func machine(target: Int) throws -> PS1Machine<NoTracer> {
            let machine = makeMachine(bios: makeBIOS([
                MIPS.lui(k0, 0x1F80), MIPS.lui(t0, 0x0704), MIPS.ori(t0, t0, 0x0010), MIPS.sw(t0, 0x1814, k0), // Y2 256
                MIPS.ori(t0, zero, 0x40), MIPS.sw(t0, 0x1074, k0), // I_MASK: timer 2
                MIPS.ori(t0, zero, 0x401), MIPS.mtc0(t0, UInt32(COP0Register.sr)), // IM2, IEc; vectors in RAM
                MIPS.ori(t2, zero, 4000), MIPS.addiu(t2, t2, -1), MIPS.bne(t2, zero, -2), MIPS.nop, // a wait
                MIPS.ori(t0, zero, target), MIPS.sw(t0, 0x1128, k0),
                MIPS.ori(t0, zero, 0x210), MIPS.sw(t0, 0x1124, k0), // system clock / 8, IRQ at the target
            ] + halt))
            return machine
        }
        let probe = try machine(target: 0xFFFF)
        probe.runFrame()
        let atBlank = Int(try probe.bus.load32(0x1F80_1120))
        var overran: [Int] = [], deferred = 0
        for target in (atBlank - 30)...atBlank {
            let machine = try machine(target: target)
            machine.runFrame()
            if machine.cycles > UInt64(blank + 1) { overran.append(target) }
            if machine.cpu.pc == 0x8000_0080 { deferred += 1 }
        }
        #expect(overran.isEmpty, "frames ended past the blank for timer targets \(overran)")
        #expect(deferred > 0, "no target had the interrupt taken just before the blank")
    }

    @Test func anInterruptRaisedAtASlicesEndIsTakenAfterTheNextInstruction() throws {
        // SwanStation's recorded RAM: the vertical blank's handler is entered one instruction after the
        // frame ends, EPC the instruction after it.
        let program: [UInt32] = [
            MIPS.lui(t0, 0x1F80), MIPS.ori(t1, zero, 1), MIPS.sw(t1, 0x1074, t0), // I_MASK: the vertical blank
            MIPS.ori(t1, zero, 0x401), MIPS.mtc0(t1, UInt32(COP0Register.sr)), // IM2, IEc; vectors in RAM
        ] + [UInt32](repeating: MIPS.nop, count: 0x4000)
        let machine = makeMachine(bios: makeBIOS(program))
        machine.runFrame()
        let next = machine.cpu.pc
        #expect(machine.cpu.cop0Register(COP0Register.cause) & 0x7C == 0)
        machine.runSlice()
        #expect(machine.cpu.cop0Register(COP0Register.epc) == next + 4)
        #expect((machine.cpu.cop0Register(COP0Register.cause) >> 2) & 0x1F == ExceptionCode.interrupt.rawValue)
    }
}
