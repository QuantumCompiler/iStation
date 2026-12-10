// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessSession
import Testing

/// What a personal build's session adds: the tracing console's instructions run, its debug snapshot,
/// and the BIOS's putchar captured when asked (6a, for 5f's Tools and drawer).
@Suite struct PersonalSessionTests {
    let clock = ManualClock()

    @Test func instructionsGrowFrameByFrame() async throws {
        let session = ConsoleSession(clock: clock)
        #expect(await session.snapshot.instructions == 0)
        try await session.powerOn(bios: shellBIOS(), exe: okEXE)
        #expect(await session.snapshot.instructions == 0) // powered on, nothing run yet
        var ticks = Ticks(clock)
        var counts: [UInt64] = []
        for _ in 0..<3 {
            #expect(await ticks.run(1, session))
            counts.append(await session.snapshot.instructions)
        }
        #expect(counts[0] > 0)
        #expect(counts[1] > counts[0] && counts[2] > counts[1])
        await session.reset()
        #expect(await session.snapshot.instructions == 0) // a fresh machine counts from zero
        await session.stop()
    }

    @Test func theRealClockTestsBIOSKeepsItsFramesCheap() async throws {
        // The real-clock tests' ceiling catches a racing loop only while their BIOS's frame costs far less
        // than a sixtieth in the build swift test runs (M3, 2026-11-29). Counted, not timed, so load can't
        // move it: idling in ROM, a frame retires 28,310 instructions; looping in RAM, as `shellBIOS()`'s
        // shell does, 566,202, which unoptimized cost 41.5 ms and left 5b's ceiling no teeth.
        let session = ConsoleSession(clock: clock)
        try await session.powerOn(bios: realClockBIOS())
        var ticks = Ticks(clock)
        #expect(await ticks.run(2, session))
        let perFrame = await session.snapshot.instructions / 2
        #expect(perFrame > 0)
        #expect(perFrame <= 30_000, "\(perFrame) instructions a frame")
        await session.stop()
    }

    @Test func theDebugSnapshotIsThereOncePoweredOn() async throws {
        let session = ConsoleSession(clock: clock)
        #expect(await session.snapshot.debugSnapshot == nil)
        try await session.powerOn(bios: shellBIOS(printing: "BIOS "), exe: okEXE)
        let powered = try #require(await session.snapshot.debugSnapshot)
        #expect(powered.frame == 0)
        #expect(powered.pc == 0xBFC0_0000) // the reset vector
        var ticks = Ticks(clock)
        #expect(await ticks.run(2, session))
        let snapshot = await session.snapshot
        let debug = try #require(snapshot.debugSnapshot)
        #expect(debug.frame == snapshot.frame)
        #expect(debug.tty == "BIOS OK")
        #expect(debug.ttySinceEXE == "OK")
        #expect(debug.cycles > 0)
        await session.stop()
        #expect(await session.snapshot.debugSnapshot == debug) // the last values, kept once stopped
    }

    @Test func putcharIsHeardOnlyWhenCaptured() async throws {
        let captured = ConsoleSession(clock: clock)
        try await captured.powerOn(bios: putcharBIOS(), capturesBIOSPutchar: true)
        var ticks = Ticks(clock)
        #expect(await ticks.run(1, captured))
        #expect(await captured.snapshot.debugSnapshot?.tty == "A")
        let plainClock = ManualClock()
        let unheard = ConsoleSession(clock: plainClock)
        try await unheard.powerOn(bios: putcharBIOS())
        var plainTicks = Ticks(plainClock)
        #expect(await plainTicks.run(1, unheard))
        #expect(await unheard.snapshot.debugSnapshot?.tty == "")
        // Reset powers on as it was powered on: still captured.
        await captured.reset()
        ticks.restart()
        #expect(await ticks.run(1, captured))
        #expect(await captured.snapshot.debugSnapshot?.tty == "A")
        await captured.stop()
        await unheard.stop()
    }

    /// VRAM on demand, for the Tools pane (6b): the console's 1024 × 512 halfwords, never in a snapshot.
    @Test func theVRAMSnapshotIsTheConsolesVRAMAfterAProgramFillsIt() async throws {
        let session = ConsoleSession(clock: clock)
        #expect(await session.vramSnapshot() == nil, "no console before power-on")
        try await session.powerOn(bios: shellBIOS(), exe: redCornerEXE)
        var ticks = Ticks(clock)
        #expect(await ticks.run(2, session))
        let vram = try #require(await session.vramSnapshot())
        #expect(vram.count == 1024 * 512)
        // The program's fill, VRAM's top-left 16 × 16 in red (001Fh); every other halfword as the GPU
        // powered on, zero.
        let filled = vram.indices.allSatisfy { vram[$0] == ($0 % 1024 < 16 && $0 / 1024 < 16 ? 0x001F : 0) }
        #expect(filled)

        // The console's own VRAM, over the same BIOS, EXE and frames.
        let console = PS1Console()
        try console.powerOn(bios: shellBIOS())
        console.boot(exe: redCornerEXE)
        console.runFrame()
        console.runFrame()
        let same = vram == console.vramSnapshot // one Bool: a failure shouldn't print 1 MB twice
        #expect(same)

        // Read as the Tools pane reads it, through the controls it holds.
        let controls: any ConsoleSessionControls = session
        let throughTheControls = await controls.vramSnapshot() == vram
        #expect(throughTheControls)
        await session.stop()
        #expect(await session.vramSnapshot() == nil, "the console released once stopped")
    }
}
#endif
