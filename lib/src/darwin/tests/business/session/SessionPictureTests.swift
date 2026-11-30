// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
@testable import BusinessSession
import SupportMIPS
import Testing

/// The pieces the pictures' programs are built from: words written to the GPU's ports, s0 holding the
/// I/O ports' page, 0x1F800000.
private enum GPUWords {
    static let gp0 = 0x1810, gp1 = 0x1814

    /// `value` into `register`.
    static func load(_ register: UInt32, _ value: UInt32) -> [UInt32] {
        [MIPS.lui(register, Int(value >> 16)), MIPS.ori(register, register, Int(value & 0xFFFF))]
    }

    /// `word` written to the GPU port at `port`.
    static func gp(_ port: Int, _ word: UInt32) -> [UInt32] { load(t0, word) + [MIPS.sw(t0, port, s0)] }

    /// The display on at 320 × 240, 15 bits, from VRAM's (0, 0) (psx-spx's GP1(05h), (07h), (08h) and (03h)).
    static let displayOn = [MIPS.lui(s0, 0x1F80)]
        + gp(gp1, 0x0500_0000) + gp(gp1, 0x0700_0000 | 0x100 << 10 | 0x10) + gp(gp1, 0x0800_0001) + gp(gp1, 0x0300_0000)
}

/// A PS-EXE built in code that turns the display on and fills VRAM's top-left 16 × 16 in red (GP0(02h)),
/// then idles. Its picture is red there and black elsewhere.
let redCornerEXE: PSEXE = {
    let code = GPUWords.displayOn
        + GPUWords.gp(GPUWords.gp0, 0x0200_00F8) + GPUWords.gp(GPUWords.gp0, 0) + GPUWords.gp(GPUWords.gp0, 16 << 16 | 16)
        + halt
    return PSEXE(pc: 0x8001_0000, destination: 0x8001_0000, text: bytes(code))
}()

/// A PS-EXE built in code that turns the display on, then at each vertical blank — I_STAT's bit 0,
/// polled with interrupts off and acknowledged by writing it 0 (psx-spx, "Interrupt Control") — fills
/// VRAM's top-left 16 × 16 in the next shade of red, 8 more each time, so one more in 15 bits. A frame
/// ends at its vertical blank, so frame n's picture holds the fill made at the start of frame n: red
/// `n − 1`, wrapping at 32, a different colour in every frame.
let changingRedEXE: PSEXE = {
    let constants = [
        MIPS.ori(s1, zero, 0), // the red, 0 to 248
        MIPS.lui(a0, 0x0200), // GP0(02h)'s command, its colour 0
        MIPS.lui(a1, 16), MIPS.ori(a1, a1, 16), // the fill's size: 16 × 16 at (0, 0)
    ] + GPUWords.load(t2, 0xFFFF_FFFE) // I_STAT's acknowledgement: bit 0 cleared, the rest kept
    let eachVerticalBlank = [
        MIPS.lw(t1, 0x1070, s0), MIPS.nop, MIPS.andi(t1, t1, 1), MIPS.beq(t1, zero, -4), MIPS.nop, // wait for it
        MIPS.sw(t2, 0x1070, s0), // acknowledge it
        MIPS.addiu(s1, s1, 8), MIPS.andi(s1, s1, 0xFF), MIPS.or(a2, s1, a0),
        MIPS.sw(a2, GPUWords.gp0, s0), MIPS.sw(zero, GPUWords.gp0, s0), MIPS.sw(a1, GPUWords.gp0, s0),
        MIPS.beq(zero, zero, -13), MIPS.nop, // and wait for the next
    ]
    return PSEXE(pc: 0x8001_0000, destination: 0x8001_0000, text: bytes(GPUWords.displayOn + constants + eachVerticalBlank))
}()

/// The red `changingRedEXE`'s frame `frame` shows in its corner, as its picture's first halfword's low
/// byte: 15-bit red is bits 0–4, so `n − 1` from frame 2, and nothing filled yet in frame 1.
private func changingRed(atFrame frame: Int) -> UInt8 {
    UInt8((frame - 1) & 31)
}

/// The picture's place in the session's snapshot: taken from the console after each frame, the latest
/// only (6b).
@Suite struct SessionPictureTests {
    let clock = ManualClock()

    @Test func eachFramesSnapshotCarriesTheConsolesPicture() async throws {
        let session = ConsoleSession(clock: clock)
        try await session.powerOn(bios: shellBIOS(), exe: redCornerEXE)
        #expect(await session.snapshot.picture == nil) // no frame yet
        var ticks = Ticks(clock)
        #expect(await ticks.run(2, session))
        let picture = try #require(await session.snapshot.picture)
        #expect(picture.width == 320 && picture.height == 240 && picture.depth == .fifteenBit)
        let frame = await session.snapshot.frame
        #expect(picture.frame == 2 && picture.frame == frame) // cut at the snapshot's frame
        #expect(picture.bytes[0] == 0x1F && picture.bytes[1] == 0x00) // red F8h 00h 00h is 001Fh
        #expect(picture.bytes[16 * 2] == 0 && picture.bytes[16 * 640] == 0) // right of it and below it, black

        // The console's own, over the same BIOS, EXE and frames.
        let console = PS1Console()
        try console.powerOn(bios: shellBIOS())
        console.boot(exe: redCornerEXE)
        console.runFrame()
        console.runFrame()
        let same = console.picture == picture // one Bool: a failure shouldn't print both
        #expect(same)

        // Kept while paused and once stopped, with the frame; gone at a reset until the next frame.
        await session.pause()
        #expect(await session.snapshot.picture == picture)
        await session.reset()
        #expect(await session.snapshot.picture == nil)
        ticks.restart()
        #expect(await ticks.run(2, session))
        #expect(await session.snapshot.picture == picture)
        await session.stop()
        let stopped = await session.snapshot
        #expect(stopped.state == .stopped && stopped.picture == picture)
    }

    @Test func aDisplayNeverTurnedOnGivesNoPicture() async throws {
        let session = ConsoleSession(clock: clock)
        try await session.powerOn(bios: shellBIOS(), exe: okEXE)
        var ticks = Ticks(clock)
        #expect(await ticks.run(3, session))
        #expect(await session.snapshot.picture == nil)
        await session.stop()
    }

    /// The program's picture changes every frame, each frame's numbered by it, and each snapshot holds
    /// its own frame's: one kept from an earlier frame stays as it was.
    @Test func aPictureThatChangesEachFrameIsEachFramesOwn() async throws {
        let session = ConsoleSession(clock: clock)
        try await session.powerOn(bios: shellBIOS(), exe: changingRedEXE)
        var ticks = Ticks(clock)
        var pictures: [PS1Picture] = []
        for _ in 1...5 {
            #expect(await ticks.run(1, session))
            pictures.append(try #require(await session.snapshot.picture))
        }
        #expect(pictures.map(\.frame) == [1, 2, 3, 4, 5])
        #expect(pictures.map { $0.bytes[0] } == (1...5).map(changingRed(atFrame:)))
        #expect(Set(pictures.map { $0.bytes[0] }).count == 5, "a different colour in every frame")
        #expect(pictures.allSatisfy { $0.bytes[16 * 2] == 0 && $0.bytes[16 * 640] == 0 }) // the fill's 16 × 16 alone
        await session.stop()
    }

    /// "Never queued": a reader that falls behind gets the newest snapshot alone, its picture the latest
    /// frame's — the colour of none of the frames before it.
    @Test func aStreamReadLateGivesOnlyTheNewestPicture() async throws {
        let session = ConsoleSession(clock: clock)
        try await session.powerOn(bios: shellBIOS(), exe: changingRedEXE)
        let stream = await session.snapshots()
        var ticks = Ticks(clock)
        #expect(await ticks.run(5, session))
        var reader = stream.makeAsyncIterator()
        let newest = try #require(await reader.next())
        let current = await session.snapshot
        #expect(newest.frame == 5 && current.frame == 5)
        let picture = try #require(newest.picture)
        #expect(picture.frame == 5)
        #expect(picture.bytes[0] == changingRed(atFrame: 5))
        #expect(!(1...4).map(changingRed(atFrame:)).contains(picture.bytes[0]), "no earlier frame's picture")
        #expect(newest.picture == current.picture)
        await session.stop()
        // After the newest, only what came since: the stopped snapshot, then the end.
        #expect(await reader.next()?.state == .stopped)
        #expect(await reader.next() == nil)
    }
}
