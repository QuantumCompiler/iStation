// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessR3000A
import SupportMIPS
import Testing

/// The DMA controller's timing and DICR's per-block and bus-error bits (psx-spx, "DMA Channels").
/// Its programs run with the instruction cache enabled, as the BIOS leaves it (`enablingTheInstructionCache`).
@Suite struct DMATimingTests {
    static let dpcrGPU: UInt32 = 0x0765_4321 | 0x0000_0800
    static let dpcrSPU: UInt32 = 0x0765_4321 | 0x0008_0000
    static let dpcrOTC: UInt32 = 0x0765_4321 | 0x0800_0000

    /// A program that reads timer 2, stores `control` to the channel control register at `chcr`,
    /// and reads timer 2 again: t1 − t0 is the store's cost, its stall included.
    func timedStart(_ machine: PS1Machine<NoTracer>, chcr: UInt32, control: UInt32) throws {
        try machine.bus.store32(0x1F80_1124, 0) // timer 2: the system clock
        machine.load(makeEXE([
            MIPS.lui(k0, 0x1F80),
            MIPS.lui(t2, Int(control >> 16)), MIPS.ori(t2, t2, Int(control & 0xFFFF)),
            MIPS.lw(t0, 0x1120, k0),
            MIPS.sw(t2, Int(chcr & 0xFFFF), k0),
            MIPS.lw(t1, 0x1120, k0),
        ] + halt))
        machine.runSlice()
        machine.runSlice()
    }

    func elapsed(_ machine: PS1Machine<NoTracer>) -> UInt32 {
        machine.cpu.register(Int(t1)) &- machine.cpu.register(Int(t0))
    }

    @Test func aTransferStallsTheCPUForItsWords() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        try bus.store32(0x1F80_10F0, Self.dpcrOTC)
        try bus.store32(0x1F80_10E0, 0x0010_0400)
        try bus.store32(0x1F80_10E4, 0x100) // 100h words
        try timedStart(machine, chcr: 0x1F80_10E8, control: 0x1100_0002)
        // psx-spx: OTC moves 100h words in 0110h clocks. The first lw costs 3 (an I/O read), the sw
        // its fetch, 5 — the first of a line the instruction cache fills (8d) — and the stall 272: the
        // second lw reads 280 cycles after the first.
        #expect(elapsed(machine) == 3 + 5 + 0x110)
        #expect(try bus.load32(0x8010_0400) == 0x0010_03FC) // and the table is cleared
    }

    @Test func anSPUTransferCostsItsSlowerWords() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        try bus.store32(0x1F80_10F0, Self.dpcrSPU)
        try bus.store32(0x1F80_10C0, 0x0000_1000)
        try bus.store32(0x1F80_10C4, 0x0001_0100) // one block of 100h words
        try timedStart(machine, chcr: 0x1F80_10C8, control: 0x0100_0201)
        // psx-spx: the SPU takes 0420h clocks per 100h words; the sw's fetch fills its cache line (5).
        #expect(elapsed(machine) == 3 + 5 + 0x420)
    }

    @Test func aLinkedListCostsItsHeadersAndWords() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        // Two packets of 7 words (GP0 NOPs), at 1000h and 2000h, the second ending the list.
        try bus.store32(0x8000_1000, 0x0700_2000)
        try bus.store32(0x8000_2000, 0x07FF_FFFF)
        try bus.store32(0x1F80_10F0, Self.dpcrGPU)
        try bus.store32(0x1F80_10A0, 0x0000_1000)
        try timedStart(machine, chcr: 0x1F80_10A8, control: 0x0100_0401)
        // psx-spx: the GPU's 1 clock a word, 0110h per 100h; the two headers and 14 words are 10h
        // words, 11h clocks; the sw's fetch fills its cache line (5).
        #expect(elapsed(machine) == 3 + 5 + 0x11)
        #expect(try bus.load32(0x1F80_10A0) == 0x00FF_FFFF)
    }

    @Test func choppingLetsTheCPURunInItsWindows() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        for word in 0..<16 { try bus.store32(0x8000_1000 + UInt32(word) * 4, 0xAAAA_AAAA) }
        try bus.store32(0x1F80_10F0, Self.dpcrGPU)
        try bus.store32(0x1F80_10A0, 0x0000_1000)
        try bus.store32(0x1F80_10A4, 16) // 16 words
        // The CPU counts in s0 meanwhile: 3 cycles a pass, from RAM.
        machine.load(makeEXE([MIPS.addiu(s0, s0, 1), MIPS.beq(zero, zero, -2), MIPS.nop]))
        // GPU to RAM, sync mode 0, chopping: DMA windows of 1 << 2 = 4 words, CPU windows of 1 << 7 = 128
        // cycles, started at once.
        try bus.store32(0x1F80_10A8, 0x1170_0100 | 0x0002_0000)
        // psx-spx: the first DMA window moves 4 words, and MADR and BCR follow it. (Read without loads,
        // whose wait states the next slice would count as the CPU's.)
        let gpuChannel = { bus.dma.channels[2] }
        #expect(bus.peek32(0x8000_100C) == 0)
        #expect(bus.peek32(0x8000_1010) == 0xAAAA_AAAA)
        #expect(gpuChannel().base == 0x0000_1010)
        #expect(gpuChannel().blockSize == 12)

        // Then the CPU runs for its window: the first slice (about 100 cycles) moves nothing more.
        machine.runSlice()
        #expect(gpuChannel().blockSize == 12)
        #expect(machine.cpu.register(Int(s0)) > 0)

        // Three CPU windows of 128 cycles after the first window the last has moved.
        var slices = 0
        while gpuChannel().blockSize != 0, slices < 100 {
            machine.runSlice()
            slices += 1
        }
        #expect(try bus.load32(0x1F80_10A8) & 0x0100_0000 == 0) // done
        #expect(gpuChannel().base == 0x0000_1040)
        #expect(bus.peek32(0x8000_103C) == 0)
        // The CPU ran its three windows, 384 cycles, counted in passes of 3 — and not much more: the
        // windows end within a slice of it, and their 16 words took 17 cycles.
        let cpuCycles = machine.cpu.register(Int(s0)) * 3
        #expect(cpuCycles >= 3 * 128 - 3)
        #expect(machine.cycles < 3 * 128 + 17 + 120)
        #expect(cpuCycles < 3 * 128 + 120)
    }

    @Test func choppingStartedWithinASliceCreditsTheCPUOnlyFromItsStart() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        try bus.store32(0x1F80_10F0, Self.dpcrGPU)
        try bus.store32(0x1F80_10A0, 0x0000_1000)
        try bus.store32(0x1F80_10A4, 16)
        // GPU to RAM, chopping: DMA windows of 4 words, CPU windows of 1 << 6 = 64 cycles.
        let control: UInt32 = 0x1160_0100 | 0x0002_0000
        machine.load(makeEXE([
            MIPS.lui(k0, 0x1F80), MIPS.lui(t2, Int(control >> 16)), MIPS.ori(t2, t2, Int(control & 0xFFFF)),
        ] + Array(repeating: MIPS.nop, count: 17) + [
            // Cycle 40, five cache lines of 8 cycles in (each line's first fetch fills it, 8d): the first
            // window, 4 words in 4.25 cycles.
            MIPS.sw(t2, 0x10A8, k0),
        ] + halt))
        machine.runSlice()
        // The CPU has run about 100 − 40 − 4 = 56 cycles since the store: short of its 64-cycle window,
        // so no second DMA window yet. The 40 cycles before the store aren't the window's.
        #expect(bus.dma.channels[2].blockSize == 12)
        // The next slice's 100 or so CPU cycles cover the first window's last 8 and the whole second
        // window's 64: two more DMA windows, 4 words left.
        machine.runSlice()
        #expect(bus.dma.channels[2].blockSize == 4)
    }

    @Test func aSyncMode1BlockMovedAtASlicesEndStallsTheNextSlice() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        try bus.store32(0x1F80_10F0, Self.dpcrSPU)
        try bus.store32(0x1F80_10C0, 0x0000_1000)
        try bus.store32(0x1F80_10C4, 0x0002_0100) // two blocks of 100h words
        try bus.store32(0x1F80_10C8, 0x0100_0201)
        // psx-spx: the SPU's 100h words take 0420h clocks. The store moved the first block: the slice
        // after it is that stall, and the CPU runs nothing in it (1056 cycles, past a slice's 100).
        var start = machine.cycles, fetches = machine.cpu.cycles
        machine.runSlice()
        #expect(machine.cycles - start == 0x420)
        #expect(machine.cpu.cycles == fetches)
        // Its end moved the second block: the next slice is that block's stall.
        start = machine.cycles
        machine.runSlice()
        #expect(machine.cycles - start == 0x420)
        #expect(machine.cpu.cycles == fetches)
        #expect(bus.dma.channels[4].blockCount == 0)
        // Then the CPU runs again.
        machine.runSlice()
        #expect(machine.cpu.cycles > fetches)
    }

    @Test func aPerBlockBitInterruptsForEveryBlock() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        try bus.store32(0x1F80_10F0, Self.dpcrSPU)
        // psx-spx DICR: bit 23 the master enable, bit 20 the SPU's, and bit 4, "interrupts can occur
        // for every slice and linked-list transfer".
        let dicr: UInt32 = 0x0090_0010
        try bus.store32(0x1F80_10F4, dicr)
        try bus.store32(0x1F80_10C0, 0x0000_1000)
        try bus.store32(0x1F80_10C4, 0x0003_0004) // three blocks of four words
        try bus.store32(0x1F80_10C8, 0x0100_0201)
        #expect(try bus.load32(0x1F80_10C4) == 0x0002_0004) // the first block has moved...
        #expect(try bus.load32(0x1F80_10F4) & 0x9000_0000 == 0x9000_0000) // ...and flagged
        try bus.store32(0x1F80_10F4, dicr | 0x1000_0000) // acknowledged
        #expect(try bus.load32(0x1F80_10F4) & 0x9000_0000 == 0)
        try bus.store32(0x1F80_1070, 0)
        machine.runSlice()
        #expect(try bus.load32(0x1F80_10C4) == 0x0001_0004)
        #expect(try bus.load32(0x1F80_10F4) & 0x9000_0000 == 0x9000_0000)
        #expect(try bus.load32(0x1F80_1070) & Interrupt.dma.rawValue != 0)

        // Without bit 4, only the whole transfer's end flags.
        try bus.store32(0x1F80_10F4, 0x0090_0000 | 0x1000_0000)
        try bus.store32(0x1F80_10C4, 0x0003_0004)
        try bus.store32(0x1F80_10C8, 0x0100_0201)
        #expect(try bus.load32(0x1F80_10F4) & 0x9000_0000 == 0)
        machine.runSlice()
        #expect(try bus.load32(0x1F80_10F4) & 0x9000_0000 == 0)
        machine.runSlice()
        #expect(try bus.load32(0x1F80_10F4) & 0x9000_0000 == 0x9000_0000)
    }

    @Test func aTransferOutsideRAMRaisesTheBusErrorFlag() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        try bus.store32(0x1F80_10F0, Self.dpcrOTC)
        try bus.store32(0x1F80_10E0, 0x0000_0008)
        try bus.store32(0x1F80_10E4, 4)
        try bus.store32(0x1F80_10E8, 0x1100_0002)
        // psx-spx: counting down past 000000h wraps to FFFFFCh, outside RAM; bit 15, "raised when
        // transferring to/from an address outside of RAM", forces bit 31, and its rise is IRQ3.
        #expect(try bus.load32(0x1F80_10F4) == 0x8000_8000)
        machine.runSlice()
        #expect(try bus.load32(0x1F80_1070) & Interrupt.dma.rawValue != 0)
    }

    @Test func aLinkedListEndsAtAnAddressPast8MBWithABusError() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        try bus.store32(0x1F80_10F0, Self.dpcrGPU)
        // psx-spx: "any address above 8MB is invalid, so it is possible to stop a transfer by toggling
        // the high bit to 1. This will trigger a DMA error, reflected into the DICR register."
        try bus.store32(0x8000_1000, 0x0080_2000) // no words, then 802000h
        try bus.store32(0x8000_2000, 0x0000_3000) // never reached
        try bus.store32(0x1F80_10A0, 0x0000_1000)
        try bus.store32(0x1F80_10A8, 0x0100_0401)
        #expect(try bus.load32(0x1F80_10A8) & 0x0100_0000 == 0)
        #expect(try bus.load32(0x1F80_10A0) == 0x0080_2000)
        #expect(try bus.load32(0x1F80_10F4) & 0x8000_8000 == 0x8000_8000)

        // FFFFFFh is the normal end: no error.
        try bus.store32(0x1F80_10F4, 0)
        try bus.store32(0x8000_1000, 0x00FF_FFFF)
        try bus.store32(0x1F80_10A0, 0x0000_1000)
        try bus.store32(0x1F80_10A8, 0x0100_0401)
        #expect(try bus.load32(0x1F80_10F4) & 0x8000_8000 == 0)
    }

    @Test func timer1CountsEveryHorizontalBlankOfALongStall() throws {
        let machine = enablingTheInstructionCache(makeMachine()), bus = machine.bus
        machine.run(cycles: 5000)
        try bus.store32(0x1F80_1114, 0x100) // timer 1: the horizontal blank
        let start = machine.cycles
        // 10000h words to the GPU in one store: a stall of 11000h cycles, about 32 lines, in one slice.
        try bus.store32(0x1F80_10F0, Self.dpcrGPU)
        try bus.store32(0x1F80_10A0, 0x0010_0000)
        try bus.store32(0x1F80_10A4, 0x1000_0010)
        try bus.store32(0x1F80_10A8, 0x0100_0201)
        machine.runSlice()
        #expect(machine.cycles - start >= 0x1_1000)
        let expected = (start + 1..<machine.cycles).filter { PowerOnVideo.hblank($0) && !PowerOnVideo.hblank($0 - 1) }.count
        #expect(Int(try bus.load16(0x1F80_1110)) == expected)
    }
}
