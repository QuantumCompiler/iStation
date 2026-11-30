// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessR3000A
import SupportMIPS
import Testing

/// The power-on display's blanks at system-clock cycle `cycle` since power-on, from psx-spx's "GPU
/// Timings" and "Timers": an NTSC line is 3413 video cycles and a field 263 lines; the video clock
/// (53.693175 MHz) against the CPU's (33.8688 MHz) is 715909:451584; the horizontal blank is outside
/// GP1(06h)'s X1–X2 (power-on 200h–C00h), the vertical blank outside the display's lines Y1 to Y2 − 1
/// (10h–0FFh, Y2 SwanStation's, 8d): from line Y2, where its interrupt comes.
struct PowerOnVideo {
    static let lineUnits: UInt64 = 3413 * 451_584

    static func dot(_ cycle: UInt64) -> Int { Int(cycle * 715_909 % lineUnits / 451_584) }
    static func line(_ cycle: UInt64) -> Int { Int(cycle * 715_909 / lineUnits % 263) }
    static func hblank(_ cycle: UInt64) -> Bool { dot(cycle) < 0x200 || dot(cycle) > 0xC00 }
    static func vblank(_ cycle: UInt64) -> Bool { line(cycle) < 0x10 || line(cycle) >= 0x0FF }
}

/// psx-spx's counter, a system cycle at a time, under sync mode `mode` against `blank`: the value
/// at `end` of a counter whose mode was written at `start`. psx-spx: a mode write holds 0000h for 2
/// cycles (the first cycle counts nothing); a blank's start resets the counter in modes 1 and 2 and
/// frees it in mode 3; mode 0 pauses in the blank, mode 2 outside it, mode 3 until the first blank.
func expectedSyncedCount(mode: Int, from start: UInt64, to end: UInt64, blank: (UInt64) -> Bool) -> Int {
    var value = 0, free = false
    for cycle in start..<end {
        let isBlank = blank(cycle)
        if isBlank && !blank(cycle - 1) {
            if mode == 1 || mode == 2 { value = 0 }
            if mode == 3 { free = true }
        }
        if cycle == start { continue }
        let counts = switch mode {
        case 0: !isBlank
        case 1: true
        case 2: isBlank
        default: free
        }
        if counts { value = (value + 1) & 0xFFFF }
    }
    return value
}

/// The root counters' timing (psx-spx, "Timers"), counted within a slice.
/// Its programs run with the instruction cache enabled, as the BIOS leaves it (`enablingTheInstructionCache`).
@Suite struct TimerTimingTests {
    static let timer0: UInt32 = 0x1F80_1100, timer1: UInt32 = 0x1F80_1110, timer2: UInt32 = 0x1F80_1120

    /// A machine that has run `cycles` from power-on, so the blanks are under way.
    func machine(after cycles: UInt64 = 5000) -> PS1Machine<NoTracer> {
        let machine = enablingTheInstructionCache(makeMachine())
        machine.run(cycles: cycles)
        return machine
    }

    @Test func aCounterReadTwiceWithinASliceReadsItsOwnCycles() throws {
        let machine = enablingTheInstructionCache(makeMachine())
        try machine.bus.store32(Self.timer2 + 4, 0) // the system clock, free run
        machine.load(makeEXE([
            MIPS.lui(k0, 0x1F80),
            MIPS.lw(t0, 0x1120, k0),
            MIPS.lw(t1, 0x1120, k0),
        ] + halt))
        machine.runSlice()
        // The mode write was at cycle 0 of the slice, and psx-spx's mode write holds 0000h for 2 cycles:
        // 0, 0, 1, 2, 3, 4… lui's fetch fills its cache line, cycles 0–4 (8d), so the first lw reads at
        // cycle 5: 4. Its I/O access takes 3 cycles (MemoryControl.io, from the access-time log), so the
        // second reads at cycle 8: 7.
        #expect(machine.cpu.register(Int(t0)) == 4)
        #expect(machine.cpu.register(Int(t1)) == 7)
    }

    @Test func aWriteWithinASliceCountsFromItsOwnCycle() throws {
        let machine = enablingTheInstructionCache(makeMachine())
        machine.load(makeEXE([
            MIPS.lui(k0, 0x1F80),
            MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop,
            MIPS.sw(zero, 0x1124, k0), // timer 2's mode: the counter starts there
            MIPS.lw(t0, 0x1120, k0), // the next cycle: still held
            MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop, MIPS.nop,
            MIPS.lw(t1, 0x1120, k0),
        ] + halt))
        machine.runSlice()
        // From the first lw to the second: its 3 cycles and 9 nops, three of them the first of a cache line
        // (4 more each, 8d): 25 cycles after the write, the first held.
        #expect(machine.cpu.register(Int(t0)) == 0)
        #expect(machine.cpu.register(Int(t1)) == 24)
    }

    @Test func zretHoldsZeroForTwoCyclesAfterTheTarget() throws {
        let machine = enablingTheInstructionCache(makeMachine())
        try machine.bus.store32(Self.timer2 + 8, 4)
        try machine.bus.store32(Self.timer2 + 4, 0x08) // reset on the target
        machine.load(makeEXE([MIPS.lui(k0, 0x1F80)] + (0..<5).map { MIPS.lw(t0 + UInt32($0), 0x1120, k0) } + halt))
        machine.runSlice()
        // psx-spx: "target 0001h and ZRET set: 0000h, 0000h, 0001h, 0000h, 0000h, 0001h". With target 4,
        // from the mode write: 0, 0, 1, 2, 3, 4, 0, 0, 1, 2, 3, 4, 0, 0 — a period of 6. lui's fetch fills
        // its cache line (cycles 0–4, 8d); the reads come 3 cycles apart from cycle 5, the fourth after
        // a fill (4 more): cycles 5, 8, 11, 14, 21 read 4, 1, 4, 1, 2.
        #expect((0..<5).map { machine.cpu.register(Int(t0) + $0) } == [4, 1, 4, 1, 2])
    }

    @Test func timer0CountsTheDotClock() throws {
        let machine = self.machine()
        try machine.bus.store32(Self.timer0 + 4, 0x100) // the dot clock
        let start = machine.cycles
        machine.run(cycles: 4000)
        // psx-spx: the dot clock is the video clock over the display mode's divider, 10 for 256 dots
        // at power-on; the first system cycle after the write holds 0000h.
        let expected = (machine.cycles - start - 1) * 715_909 / (10 * 451_584)
        #expect(UInt64(try machine.bus.load16(Self.timer0)) == expected)
    }

    @Test func timer1CountsHorizontalBlanks() throws {
        let machine = self.machine()
        try machine.bus.store32(Self.timer1 + 4, 0x100) // the horizontal blank
        let start = machine.cycles
        machine.run(cycles: 20000)
        // One count at each horizontal blank's start.
        let expected = (start + 1..<machine.cycles).filter { PowerOnVideo.hblank($0) && !PowerOnVideo.hblank($0 - 1) }.count
        #expect(Int(try machine.bus.load16(Self.timer1)) == expected)
    }

    @Test(arguments: [0, 1, 2, 3])
    func timer0SyncsToTheHorizontalBlank(mode: Int) throws {
        let machine = self.machine(after: 3000)
        try machine.bus.store32(Self.timer0 + 4, UInt32(1 | mode << 1))
        let start = machine.cycles
        machine.run(cycles: 7000)
        let expected = expectedSyncedCount(mode: mode, from: start, to: machine.cycles, blank: PowerOnVideo.hblank)
        #expect(Int(try machine.bus.load16(Self.timer0)) == expected)
    }

    @Test(arguments: [0, 1, 2, 3])
    func timer1SyncsToTheVerticalBlank(mode: Int) throws {
        let machine = self.machine(after: 30000)
        try machine.bus.store32(Self.timer1 + 4, UInt32(1 | mode << 1))
        let start = machine.cycles
        machine.run(cycles: 600_000) // past the vertical blank at line 257, and on into the next field
        let expected = expectedSyncedCount(mode: mode, from: start, to: machine.cycles, blank: PowerOnVideo.vblank)
        #expect(Int(try machine.bus.load16(Self.timer1)) == expected)
    }

    @Test func timer2StopsInSyncModes0And3AndRunsIn1And2() throws {
        // psx-spx: "0 or 3 = Stop counter at current value (forever, no h/v-blank start)", "1 or 2 =
        // Free Run (same as when Synchronization Disabled)" — and none of it without bit 0.
        for (mode, runs) in [(0x1, false), (0x3, true), (0x5, true), (0x7, false), (0x6, true)] {
            let machine = self.machine()
            try machine.bus.store32(Self.timer2 + 4, UInt32(mode))
            let start = machine.cycles
            machine.run(cycles: 1000)
            #expect(UInt64(try machine.bus.load16(Self.timer2)) == (runs ? machine.cycles - start - 1 : 0), "mode \(mode)")
        }
    }

    @Test func aCountWrittenPastTheTargetWrapsBeforeReachingIt() throws {
        let machine = self.machine()
        try machine.bus.store32(Self.timer2 + 8, 0x10)
        try machine.bus.store32(Self.timer2 + 4, 0x18) // reset on the target, IRQ on the target
        try machine.bus.store32(Self.timer2, 0xFF00)
        try machine.bus.store32(0x1F80_1070, 0)
        machine.run(cycles: 200)
        // psx-spx: written above the target, the counter runs on to FFFFh and wraps; no IRQ yet.
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue == 0)
        #expect(try machine.bus.load16(Self.timer2) > 0xFF00)
        machine.run(cycles: 200)
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue != 0)
    }

    @Test func toggleModeInterruptsEverySecondTarget() throws {
        let machine = self.machine()
        try machine.bus.store32(Self.timer2 + 8, 1000)
        try machine.bus.store32(Self.timer2 + 4, 0xD8) // ZRET, IRQ on target, repeat, toggle
        try machine.bus.store32(0x1F80_1070, 0)
        // psx-spx: bit 10 is 1 after the write and toggles each time; an IRQ only when it goes to 0.
        #expect(try machine.bus.load32(Self.timer2 + 4) & 0x400 != 0)
        machine.run(cycles: 1001) // the first target: 1000 reached at cycle 1001, the write holding one
        machine.run(cycles: 200) // ...whichever slice it fell in
        #expect(try machine.bus.load32(Self.timer2 + 4) & 0x400 == 0)
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue != 0)
        try machine.bus.store32(0x1F80_1070, 0)
        machine.run(cycles: 1002) // the second, 1002 cycles on (0000h held for 2): back to 1, no IRQ
        #expect(try machine.bus.load32(Self.timer2 + 4) & 0x400 != 0)
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue == 0)
    }

    @Test func oneShotModeInterruptsOnceUntilTheModeIsWritten() throws {
        let machine = self.machine()
        try machine.bus.store32(Self.timer2 + 8, 100)
        try machine.bus.store32(Self.timer2 + 4, 0x18) // ZRET, IRQ on target, once, pulse
        try machine.bus.store32(0x1F80_1070, 0)
        machine.run(cycles: 300)
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue != 0)
        try machine.bus.store32(0x1F80_1070, 0)
        machine.run(cycles: 1000)
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue == 0)
        // Pulse mode: bit 10 reads 1 again straight after the IRQ.
        #expect(try machine.bus.load32(Self.timer2 + 4) & 0x400 != 0)
    }

    @Test func toggleModeOnceStaysAtZeroAfterItsInterrupt() throws {
        let machine = self.machine()
        try machine.bus.store32(Self.timer2 + 8, 100)
        try machine.bus.store32(Self.timer2 + 4, 0x98) // ZRET, IRQ on target, once, toggle
        try machine.bus.store32(0x1F80_1070, 0)
        machine.run(cycles: 300)
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue != 0)
        try machine.bus.store32(0x1F80_1070, 0)
        machine.run(cycles: 1000) // ten more targets
        // psx-spx: "In one-shot mode it stays at zero after the IRQ"; no IRQ follows.
        #expect(try machine.bus.load32(Self.timer2 + 4) & 0x400 == 0)
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue == 0)
    }

    @Test func oneShotFiresOnlyTheFirstOfTheTargetAndFFFFh() throws {
        let machine = self.machine()
        try machine.bus.store32(Self.timer2 + 8, 0x100)
        try machine.bus.store32(Self.timer2 + 4, 0x30) // IRQ on target and on FFFFh, once, no ZRET
        try machine.bus.store32(0x1F80_1070, 0)
        machine.run(cycles: 0x200)
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue != 0) // the target
        try machine.bus.store32(0x1F80_1070, 0)
        machine.run(cycles: 0x1_0000) // past FFFFh
        // psx-spx: "If both CMP and OVFL are enabled, only the condition that occurs first triggers".
        #expect(try machine.bus.load32(0x1F80_1070) & Interrupt.timer2.rawValue == 0)
        #expect(try machine.bus.load32(Self.timer2 + 4) & 0x1000 != 0) // FFFFh was reached all the same
    }

    @Test func timer0CountsTheDotClockOnlyOutsideTheHorizontalBlankInSyncMode0() throws {
        let machine = self.machine(after: 3000)
        try machine.bus.store32(Self.timer0 + 4, 0x101) // the dot clock, paused in the horizontal blank
        let start = machine.cycles
        machine.run(cycles: 9000)
        // The dot clock runs through the active cycles only, its remainder kept across each pause: the
        // active system cycles (the first one held) × 715909 / (10 × 451584).
        let active = UInt64(expectedSyncedCount(mode: 0, from: start, to: machine.cycles, blank: PowerOnVideo.hblank))
        #expect(UInt64(try machine.bus.load16(Self.timer0)) == active * 715_909 / (10 * 451_584))
    }

    @Test func aGP1WriteWithinASliceChangesTheBlanksFromItsOwnCycle() throws {
        let machine = enablingTheInstructionCache(makeMachine())
        // GP1(06h): X1 0, X2 FFFh: no horizontal blank anywhere on the line.
        try machine.bus.store32(0x1F80_1814, 0x06FF_F000)
        machine.load(makeEXE([
            MIPS.lui(k0, 0x1F80),
            MIPS.lui(t3, 0x0600), MIPS.ori(t3, t3, 0x0FFF), // GP1(06h): X1 FFFh, X2 0: blank throughout
            MIPS.ori(t2, zero, 1), // timer 0: system clock, sync mode 0, paused in the horizontal blank
            MIPS.sw(t2, 0x1104, k0), // cycle 8, after lui's line fill (5, 8d)
        ] + Array(repeating: MIPS.nop, count: 9) + [
            MIPS.sw(t3, 0x1814, k0), // cycle 30, the nops' two line fills among them: the blank begins
        ] + Array(repeating: MIPS.nop, count: 9) + [
            MIPS.lw(t0, 0x1100, k0),
        ] + halt))
        machine.runSlice()
        // Counted from the mode write at cycle 8 to the GP1 write at cycle 30, the first held: 21. From
        // there the counter is paused in the blank.
        #expect(machine.cpu.register(Int(t0)) == 21)
    }

    @Test func aTimerInterruptDueWithinASliceIsInIStatThere() throws {
        let machine = enablingTheInstructionCache(makeMachine())
        try machine.bus.store32(Self.timer2 + 8, 20)
        try machine.bus.store32(Self.timer2 + 4, 0x10) // IRQ on target 20: reached at cycle 21
        machine.load(makeEXE([MIPS.lui(k0, 0x1F80)] + Array(repeating: MIPS.nop, count: 29) + [
            MIPS.lw(t0, 0x1070, k0), // cycle 30
        ] + halt))
        machine.runSlice()
        #expect(machine.cpu.register(Int(t0)) & Interrupt.timer2.rawValue != 0)
    }

    @Test func switchingToPALPastItsLineEndEndsTheLine() throws {
        // psx-spx: a PAL line is 3406 video cycles against NTSC's 3413. Find a slice boundary (slices of
        // exactly 100 cycles, the RAM loop's) whose video cycle is 3406–3412, past PAL's line end.
        let machine = enablingTheInstructionCache(makeMachine())
        machine.load(makeEXE(halt))
        let boundary = try #require((1..<6000).map { UInt64($0) * 100 }.first { PowerOnVideo.dot($0) >= 3406 })
        machine.run(cycles: boundary)
        try #require(machine.cycles == boundary)
        let line = machine.bus.gpu.scanline
        try machine.bus.store32(0x1F80_1814, 0x0800_0008) // GP1(08h): PAL
        #expect(machine.bus.gpu.scanline == line + 1) // the line in progress is already over
        try #require(machine.bus.gpu.scanline == line + 1)
        machine.runSlice()
        #expect(machine.bus.gpu.scanline == line + 1) // 100 cycles into the next line, not more
    }
}
