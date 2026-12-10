// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessR3000A
import SupportMIPS
import Testing

/// What the CPU hands its bus for 8d's boot against SwanStation: an exception's thrown-away fetch,
/// stores made with the cache isolated, and CAUSE's bits as an exception and MFC0 see them. psx-spx
/// gives CAUSE's CE for Coprocessor Unusable; the rest is iStation's reading of SwanStation's recorded
/// RAM (2026-11-30).
@Suite struct BootTimingTests {
    @Test func anExceptionCostsTheWaitStatesOfTheFetchItThrowsAway() {
        // SwanStation's recorded RAM: a SYSCALL or BREAK costs the next fetch's wait states more than its
        // own — 24 cycles from the BIOS, 6 from uncached RAM, none from the cache.
        let cpu = makeCPU([MIPS.syscall, MIPS.nop])
        cpu.bus.prefetchWait = 6
        #expect(cpu.step() == TestBus.fetchCycles + 6)
        #expect(cpu.step() == TestBus.fetchCycles) // the handler's first instruction pays only its own
        let plain = makeCPU([MIPS.nop, MIPS.nop])
        plain.bus.prefetchWait = 6
        #expect(plain.step() == TestBus.fetchCycles) // no exception, nothing thrown away
    }

    @Test func aStoreWithTheCacheIsolatedGoesToTheBussCacheNotMemory() {
        // psx-spx: with SR's bit 16 set, stores go to the cache; the bus keeps the instruction cache.
        let cpu = makeCPU([MIPS.sw(t0, 0x10, t1), MIPS.sb(t0, 0x21, t1), MIPS.lw(t2, 0x10, t1), MIPS.nop])
        cpu.setCOP0Register(COP0Register.sr, 0x0001_0000)
        cpu[t0] = 0x1234_5678
        cpu[t1] = data
        cpu.run(4)
        #expect(cpu.bus.isolatedStores == [data + 0x10, data + 0x21])
        #expect(cpu.bus.isolatedValues == [0x1234_5678, 0x1234_5678]) // rt whole: a tag write's valid bits
        #expect(cpu.bus.word(at: data + 0x10) == 0)
    }

    @Test(arguments: [
        // A load or store to nothing (TestBus: past 2 MB) is a bus error; its opcode's bits 26-27 —
        // LW 23h: 3, SB 28h: 0, LH 21h: 1, SH 29h: 1, SWL 2Ah: 2 — are CAUSE's bits 28-29.
        (MIPS.lw(t0, 0, t1), UInt32(3)),
        (MIPS.sb(t0, 0, t1), UInt32(0)),
        (MIPS.lh(t0, 0, t1), UInt32(1)),
        (MIPS.sh(t0, 0, t1), UInt32(1)),
        (MIPS.swl(t0, 0, t1), UInt32(2)),
    ])
    func everyExceptionsCAUSEBits28And29AreItsOpcodesBits26And27(_ instruction: UInt32, _ bits: UInt32) {
        let cpu = makeCPU([instruction, MIPS.nop])
        cpu[t1] = 0x8040_0000
        cpu.step()
        #expect(cpu.exceptionCode == ExceptionCode.busErrorData.rawValue)
        #expect(cpu.exceptionCoprocessor == bits)
    }

    @Test func anAddressErrorAndABreakReportTheirOpcodesBitsToo() {
        let misaligned = makeCPU([MIPS.lw(t0, 2, zero), MIPS.nop]) // LW, 23h: 3
        misaligned.step()
        #expect(misaligned.exceptionCode == ExceptionCode.addressErrorLoad.rawValue)
        #expect(misaligned.exceptionCoprocessor == 3)
        let brk = makeCPU([MIPS.break, MIPS.nop]) // SPECIAL, 00h: 0, CE left by no earlier exception
        brk.setCOP0Register(COP0Register.cause, 0x3000_0000)
        brk.step()
        #expect(brk.exceptionCode == ExceptionCode.breakpoint.rawValue)
        #expect(brk.exceptionCoprocessor == 0)
    }

    @Test func anInterruptsCAUSEBits28And29AreTheNextInstructionsOpcodeBits26And27() {
        // SwanStation's recorded RAM shows an interrupt's CAUSE bits 28-29 holding the opcode bits 26-27
        // of the instruction it comes before.
        let cpu = makeCPU([MIPS.lw(t0, 0, zero), MIPS.addiu(t0, t0, 1)]) // opcodes 23h and 09h: 3 and 1
        cpu.setCOP0Register(COP0Register.sr, 0x0000_0401) // IM2, IEc
        cpu.bus.interruptPending = true
        cpu.handleInterrupts()
        #expect(cpu.exceptionCode == ExceptionCode.interrupt.rawValue)
        #expect(cpu.exceptionCoprocessor == 3)
        let next = makeCPU([MIPS.addiu(t0, t0, 1)])
        next.setCOP0Register(COP0Register.sr, 0x0000_0401)
        next.bus.interruptPending = true
        next.handleInterrupts()
        #expect(next.exceptionCoprocessor == 1)
    }

    @Test func mfc0ReadsCAUSEsInterruptBitAsTheLineIsNow() {
        // SwanStation's recorded RAM: a handler that acknowledges I_STAT and then reads CAUSE sees bit 10
        // clear, where it was set when the interrupt was taken.
        let cpu = makeCPU([MIPS.mfc0(t0, 13), MIPS.nop, MIPS.mfc0(t1, 13), MIPS.nop])
        cpu.bus.interruptPending = true
        cpu.run(2)
        #expect(cpu[t0] & 0x400 != 0)
        cpu.bus.interruptPending = false
        cpu.run(2)
        #expect(cpu[t1] & 0x400 == 0)
    }
}
