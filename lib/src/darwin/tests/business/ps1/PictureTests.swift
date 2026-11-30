// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

@testable import BusinessPS1
import BusinessR3000A
import SupportMIPS
import Testing

/// Programs built in code that set the display as a game does — GP1(05h)'s start in VRAM, (06h)'s
/// horizontal range, (07h)'s vertical range, (08h)'s mode and (03h)'s display on (psx-spx, "GPU Display
/// Control Commands (GP1)") — and fill or upload known rectangles (GP0(02h), GP0(A0h)), then print
/// "drawn" and idle.
enum DisplayProgram {
    /// GP1(08h)'s bits (psx-spx, "GP1(08h) - Display mode"): the width (bits 0–1, and bit 6 for 368),
    /// 480 lines (bit 2, only with interlace), 24 bits a pixel (bit 4) and interlace (bit 5).
    static let width256: UInt32 = 0, width320: UInt32 = 1, width512: UInt32 = 2, width640: UInt32 = 3, width368: UInt32 = 0x40
    static let lines480: UInt32 = 0x04, depth24: UInt32 = 0x10, interlace: UInt32 = 0x20

    /// `word` written to GP1 (0x1F801814, s0 holding 0x1F800000).
    static func gp1(_ word: UInt32) -> [UInt32] {
        GPUProgramTests.load(t0, word) + [MIPS.sw(t0, 0x1814, s0)]
    }

    /// `words` written to GP0 (0x1F801810), one after another.
    static func gp0(_ words: [UInt32]) -> [UInt32] {
        words.flatMap { GPUProgramTests.load(t0, $0) + [MIPS.sw(t0, 0x1810, s0)] }
    }

    /// The display set up: its start at (`x`, `y`) in VRAM, a horizontal range of 320 pixels' video
    /// cycles (which the picture's width doesn't follow), the vertical range `y1` to `y2` in scanlines,
    /// `mode`, and the display on unless `enabled` is false.
    static func display(x: Int, y: Int, y1: Int = 0x10, y2: Int = 0x100, mode: UInt32, enabled: Bool = true) -> [UInt32] {
        var code = gp1(0x0500_0000 | UInt32(y) << 10 | UInt32(x))
        code += gp1(0x0600_0000 | 0xC60 << 12 | 0x260)
        code += gp1(0x0700_0000 | UInt32(y2) << 10 | UInt32(y1))
        code += gp1(0x0800_0000 | mode)
        if enabled { code += gp1(0x0300_0000) }
        return code
    }

    /// GP0(02h): `width` × `height` at (`x`, `y`) in `color`, its channels' low 3 bits dropped. psx-spx:
    /// X a multiple of 16 and the width rounded up to 16, as every fill here already is.
    static func fill(_ color: GPUProgramTests.Color, x: Int, y: Int, width: Int, height: Int) -> [UInt32] {
        gp0([0x0200_0000 | color.word, GPUProgramTests.xy(x, y), GPUProgramTests.xy(width, height)])
    }

    /// GP0(A0h): `halfwords` uploaded to `width` × `height` at (`x`, `y`), two to a word, the low one
    /// first (psx-spx, "GPU Memory Transfer Commands"). An even count.
    static func upload(x: Int, y: Int, width: Int, height: Int, _ halfwords: [UInt16]) -> [UInt32] {
        let data = stride(from: 0, to: halfwords.count, by: 2).map { UInt32(halfwords[$0 + 1]) << 16 | UInt32(halfwords[$0]) }
        return gp0([0xA000_0000, GPUProgramTests.xy(x, y), GPUProgramTests.xy(width, height)] + data)
    }

    /// A console booted by a BIOS built in code with `program` as its PS-EXE, after `frames` frames.
    static func run(_ program: [UInt32], frames: Int = 2) throws -> PS1Console {
        let console = PS1Console()
        try console.powerOn(bios: shellBIOS())
        console.boot(exe: exe(program))
        for _ in 0..<frames { console.runFrame() }
        return console
    }

    /// `program` as a PS-EXE: s0 set to the I/O ports' page first, then "drawn" printed at its end.
    static func exe(_ program: [UInt32]) -> PSEXE {
        makeEXE([MIPS.lui(s0, 0x1F80)] + program + printing("drawn") + halt)
    }

    /// A 15-bit picture's bytes, `pixel(column, row)` at each place, each halfword's low byte first.
    static func rows(width: Int, height: Int, _ pixel: (Int, Int) -> UInt16) -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(width * height * 2)
        for row in 0..<height {
            for column in 0..<width {
                let halfword = pixel(column, row)
                bytes.append(UInt8(halfword & 0xFF))
                bytes.append(UInt8(halfword >> 8))
            }
        }
        return bytes
    }

    /// Where `bytes` first differs from `expected`, for a failure's message; nil when they're the same.
    static func firstDifference(_ bytes: [UInt8], _ expected: [UInt8], bytesPerRow: Int) -> String? {
        guard bytes.count == expected.count else { return "\(bytes.count) bytes, not \(expected.count)" }
        guard bytes != expected, let index = bytes.indices.first(where: { bytes[$0] != expected[$0] }) else { return nil }
        return "row \(index / bytesPerRow), byte \(index % bytesPerRow): \(String(bytes[index], radix: 16)), not \(String(expected[index], radix: 16))"
    }
}

/// `PS1Console.picture`: the display area cut from VRAM once a vertical blank, as psx-spx describes it
/// (the decisions of 2026-11-22 and 2026-11-29) — from GP1(05h)'s start, wrapping at VRAM's edges, as
/// wide as GP1(08h)'s mode and as tall as GP1(07h)'s range, doubled at 480 lines and capped. Every
/// expected picture is worked out here from psx-spx's rules, never from the console's output.
@Suite struct PictureTests {
    typealias Color = GPUProgramTests.Color

    static let background = Color(red: 0x80, green: 0x40, blue: 0x20)
    static let red = Color(red: 0xF8, green: 0, blue: 0)
    static let green = Color(red: 0, green: 0xF8, blue: 0)
    static let blue = Color(red: 0, green: 0, blue: 0xF8)

    /// A colour as VRAM keeps it, and so as a 15-bit picture's halfword holds it.
    static func halfword(_ color: Color) -> UInt16 { GPUProgramTests.bgr15(color.red, color.green, color.blue) }

    @Test func a320By240Picture() throws {
        let program = DisplayProgram.display(x: 64, y: 16, mode: DisplayProgram.width320)
            + DisplayProgram.fill(Self.background, x: 64, y: 16, width: 320, height: 240)
            + DisplayProgram.fill(Self.red, x: 96, y: 48, width: 32, height: 16)
            // Beside the display area and below it: VRAM, but not the picture.
            + DisplayProgram.fill(Self.green, x: 384, y: 16, width: 16, height: 16)
            + DisplayProgram.fill(Self.blue, x: 64, y: 256, width: 16, height: 16)
        let console = try DisplayProgram.run(program)
        #expect(console.machine?.ttySinceEXE == "drawn")
        let picture = try #require(console.picture)
        #expect(picture.width == 320 && picture.height == 240 && picture.depth == .fifteenBit)
        #expect(picture.bytesPerRow == 640 && picture.bytes.count == 640 * 240)

        // Picture (column, row) is VRAM (64 + column, 16 + row): the red rectangle at columns 32–63 and
        // rows 32–47, the background everywhere else.
        let expected = DisplayProgram.rows(width: 320, height: 240) { column, row in
            (32..<64).contains(column) && (32..<48).contains(row) ? Self.halfword(Self.red) : Self.halfword(Self.background)
        }
        let difference = DisplayProgram.firstDifference(picture.bytes, expected, bytesPerRow: 640)
        #expect(difference == nil, "\(difference ?? "")")
        // As psx-spx gives them: 80h 40h 20h is 1110h, red F8h is 001Fh, each its low byte first.
        #expect(picture.bytes[0] == 0x10 && picture.bytes[1] == 0x11)
        #expect(picture.bytes[32 * 640 + 32 * 2] == 0x1F && picture.bytes[32 * 640 + 32 * 2 + 1] == 0x00)
        let same = PS1Picture(width: 320, height: 240, depth: .fifteenBit, bytes: expected, frame: 2) == picture // one Bool: a failure shouldn't print both
        #expect(same)
        #expect(picture.frame == 2 && picture.frame == console.frame, "cut at the frame that ended")
    }

    @Test func a640By480InterlacedPicture() throws {
        let mode = DisplayProgram.width640 | DisplayProgram.lines480 | DisplayProgram.interlace
        let program = DisplayProgram.display(x: 0, y: 0, mode: mode)
            + DisplayProgram.fill(Self.background, x: 0, y: 0, width: 640, height: 480)
            + DisplayProgram.fill(Self.green, x: 0, y: 1, width: 640, height: 1) // the odd field's first line
            + DisplayProgram.fill(Self.red, x: 320, y: 240, width: 64, height: 32)
            + DisplayProgram.fill(Self.blue, x: 0, y: 480, width: 640, height: 16) // below the 480 lines
            + DisplayProgram.fill(Self.blue, x: 640, y: 0, width: 16, height: 480) // beside them
        let console = try DisplayProgram.run(program)
        #expect(console.machine?.ttySinceEXE == "drawn")
        let picture = try #require(console.picture)
        // GP1(07h)'s 10h–100h is 240 lines, doubled at 480: both fields' lines, one after the other.
        #expect(picture.width == 640 && picture.height == 480 && picture.depth == .fifteenBit)
        #expect(picture.bytesPerRow == 1280 && picture.bytes.count == 1280 * 480)
        let expected = DisplayProgram.rows(width: 640, height: 480) { column, row in
            if row == 1 { return Self.halfword(Self.green) }
            return (320..<384).contains(column) && (240..<272).contains(row) ? Self.halfword(Self.red) : Self.halfword(Self.background)
        }
        let difference = DisplayProgram.firstDifference(picture.bytes, expected, bytesPerRow: 1280)
        #expect(difference == nil, "\(difference ?? "")")
        #expect(picture.bytes[479 * 1280 + 639 * 2] == 0x10) // the last line is the background's, not the blue below it
    }

    @Test func a24BitPictureIsVRAMsHalfwordsAsBytesThreeToAPixel() throws {
        // 320 pixels at 24 bits are 960 bytes, 480 halfwords: from column 800 to 1023, then 0 to 255.
        let mode = DisplayProgram.width320 | DisplayProgram.depth24
        let program = DisplayProgram.display(x: 800, y: 8, mode: mode)
            + DisplayProgram.upload(x: 800, y: 8, width: 4, height: 1, [0x2211, 0x4433, 0x6655, 0x8877])
            + DisplayProgram.upload(x: 0, y: 8, width: 2, height: 1, [0xBBAA, 0xDDCC]) // after the wrap
            + DisplayProgram.upload(x: 255, y: 9, width: 2, height: 1, [0xEEFF, 0x1234]) // row 1's last halfword, and past it
        let console = try DisplayProgram.run(program)
        #expect(console.machine?.ttySinceEXE == "drawn")
        let picture = try #require(console.picture)
        #expect(picture.width == 320 && picture.height == 240 && picture.depth == .twentyFourBit)
        #expect(picture.depth.bytesPerPixel == 3 && picture.bytesPerRow == 960 && picture.bytes.count == 960 * 240)

        var expected = [UInt8](repeating: 0, count: 960 * 240)
        expected.replaceSubrange(0..<8, with: [0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88])
        expected.replaceSubrange(448..<452, with: [0xAA, 0xBB, 0xCC, 0xDD]) // (1024 − 800) × 2 bytes in
        expected.replaceSubrange((960 + 958)..<(960 + 960), with: [0xFF, 0xEE])
        let difference = DisplayProgram.firstDifference(picture.bytes, expected, bytesPerRow: 960)
        #expect(difference == nil, "\(difference ?? "")")
        // psx-spx: red in bits 0–7, green 8–15, blue 16–23, so pixel 0 is 11h 22h 33h and pixel 1 44h 55h 66h.
        #expect(Array(picture.bytes[0..<3]) == [0x11, 0x22, 0x33] && Array(picture.bytes[3..<6]) == [0x44, 0x55, 0x66])
    }

    @Test func aStartNearVRAMsRightAndBottomEdgesWraps() throws {
        // Columns 1000–1023 then 0–295; lines 400–511 then 0–127.
        let program = DisplayProgram.display(x: 1000, y: 400, mode: DisplayProgram.width320)
            + DisplayProgram.fill(Self.red, x: 992, y: 400, width: 32, height: 16) // columns 992–999 are left of the start
            + DisplayProgram.fill(Self.green, x: 0, y: 0, width: 16, height: 16)
            + DisplayProgram.fill(Self.blue, x: 288, y: 500, width: 16, height: 12) // columns 296–303 are past the width
        let console = try DisplayProgram.run(program)
        #expect(console.machine?.ttySinceEXE == "drawn")
        let picture = try #require(console.picture)
        #expect(picture.width == 320 && picture.height == 240)
        let expected = DisplayProgram.rows(width: 320, height: 240) { column, row in
            if column < 24 && row < 16 { return Self.halfword(Self.red) }
            if (24..<40).contains(column) && (112..<128).contains(row) { return Self.halfword(Self.green) }
            if column >= 312 && (100..<112).contains(row) { return Self.halfword(Self.blue) }
            return 0
        }
        let difference = DisplayProgram.firstDifference(picture.bytes, expected, bytesPerRow: 640)
        #expect(difference == nil, "\(difference ?? "")")
    }

    /// The height is GP1(07h)'s Y2 − Y1 lines (psx-spx: "The number of lines is Y2-Y1"), doubled with
    /// 480 lines and interlace, capped at 240 or 480; 480 lines without interlace are 240 (psx-spx:
    /// "Interlace must be enabled to see all lines in 480-lines mode"). The width is the mode's alone.
    @Test(arguments: [
        (0x10, 0x100, DisplayProgram.width320, 320, 240),
        (0x10, 0x80, DisplayProgram.width320, 320, 112),
        (0x10, 0x130, DisplayProgram.width320, 320, 240), // 288 lines, capped
        (0x10, 0x80, DisplayProgram.width640 | DisplayProgram.lines480 | DisplayProgram.interlace, 640, 224),
        (0x10, 0x130, DisplayProgram.width640 | DisplayProgram.lines480 | DisplayProgram.interlace, 640, 480),
        (0x10, 0x100, DisplayProgram.width640 | DisplayProgram.lines480, 640, 240), // no interlace
        (0x10, 0x100, DisplayProgram.width512 | DisplayProgram.interlace, 512, 240), // interlace at 240 lines
        (0x10, 0x100, DisplayProgram.width256, 256, 240),
        (0x10, 0x100, DisplayProgram.width368 | DisplayProgram.width640, 368, 240), // bit 6 is 368, whatever bits 0–1 say
    ])
    func theSizeFollowsTheModeAndTheVerticalRange(y1: Int, y2: Int, mode: UInt32, width: Int, height: Int) throws {
        let console = try DisplayProgram.run(DisplayProgram.display(x: 0, y: 0, y1: y1, y2: y2, mode: mode))
        let picture = try #require(console.picture)
        #expect(picture.width == width && picture.height == height)
        #expect(picture.bytes.count == width * 2 * height)
    }

    @Test(arguments: [(0x100, 0x100), (0x100, 0x10)])
    func aVerticalRangeWithNoLinesGivesNoPicture(y1: Int, y2: Int) throws {
        let console = try DisplayProgram.run(DisplayProgram.display(x: 0, y: 0, y1: y1, y2: y2, mode: DisplayProgram.width320))
        #expect(console.machine?.ttySinceEXE == "drawn")
        #expect(console.picture == nil)
    }

    @Test func thereIsNoPictureWhilePoweredOffOrBeforeAFrame() throws {
        let console = PS1Console()
        #expect(console.picture == nil)
        console.runFrame()
        #expect(console.picture == nil)
        try console.powerOn(bios: shellBIOS())
        console.boot(exe: DisplayProgram.exe(DisplayProgram.display(x: 0, y: 0, mode: DisplayProgram.width320)))
        #expect(console.picture == nil) // powered on, but no frame has run
        console.runFrame()
        console.runFrame()
        #expect(console.picture != nil)
        try console.powerOn(bios: shellBIOS())
        #expect(console.picture == nil) // a fresh machine, its first frame still to run
        #expect(throws: PS1Error.biosSize(1000)) { try console.powerOn(bios: [UInt8](repeating: 0, count: 1000)) }
    }

    /// Ruling: a disabled display (GP1(03h), as at power-on and after GP1(00h)) gives no picture, not a
    /// black one — the player says "No picture yet" — as the BIOS starts with it off.
    @Test func aDisabledDisplayGivesNoPicture() throws {
        let console = try DisplayProgram.run(DisplayProgram.display(x: 0, y: 0, mode: DisplayProgram.width320, enabled: false)
            + DisplayProgram.fill(Self.red, x: 0, y: 0, width: 320, height: 240))
        #expect(console.machine?.ttySinceEXE == "drawn")
        #expect(console.machine?.bus.gpu.displayDisabled == true)
        #expect(console.picture == nil)

        let gpu = try #require(console.machine?.bus.gpu)
        gpu.writeGP1(0x0300_0000) // on
        console.runFrame()
        #expect(console.picture?.width == 320)
        gpu.writeGP1(0x0300_0001) // off
        console.runFrame()
        #expect(console.picture == nil)
        gpu.writeGP1(0x0300_0000)
        console.runFrame()
        #expect(console.picture != nil)
        gpu.writeGP1(0x0000_0000) // GP1(00h): psx-spx's reset turns the display off
        console.runFrame()
        #expect(console.picture == nil)
    }

    /// The console cuts each frame's picture into storage it allocated once, as large as any display
    /// area: while no one holds the last picture, a frame writes over it in place, a larger mode too.
    @Test func eachFrameCutsIntoTheSameStorage() throws {
        let console = try DisplayProgram.run(DisplayProgram.display(x: 0, y: 0, mode: DisplayProgram.width320))
        func address() -> UInt? { console.picture?.bytes.withUnsafeBufferPointer { UInt(bitPattern: $0.baseAddress) } }
        let first = try #require(address())
        console.runFrame()
        #expect(address() == first)
        let gpu = try #require(console.machine?.bus.gpu)
        gpu.writeGP1(0x0800_0000 | DisplayProgram.width640 | DisplayProgram.lines480 | DisplayProgram.interlace | DisplayProgram.depth24)
        console.runFrame()
        #expect(console.picture?.bytes.count == 640 * 3 * 480) // the largest
        #expect(address() == first)
    }

    /// A picture is a value: one kept past the next frame keeps its own bytes.
    @Test func aPictureKeptPastTheNextFrameStaysAsItWas() throws {
        let console = try DisplayProgram.run(DisplayProgram.display(x: 0, y: 0, mode: DisplayProgram.width320)
            + DisplayProgram.fill(Self.red, x: 0, y: 0, width: 320, height: 240))
        let kept = try #require(console.picture)
        let gpu = try #require(console.machine?.bus.gpu)
        gpu.writeGP1(0x0500_0000 | 240 << 10) // the start moved to line 240, below the red
        console.runFrame()
        let next = try #require(console.picture)
        #expect(kept.bytes[0] == 0x1F && next.bytes[0] == 0x00)
        #expect(kept.frame == 2 && next.frame == 3)
        let differ = kept != next
        #expect(differ)
        #expect(kept.bytes.allSatisfy { $0 == 0x1F || $0 == 0x00 } && kept.bytes.filter { $0 == 0x1F }.count == 320 * 240)
    }

    /// While a caller holds the last picture, as the session always does, the next cut writes into new
    /// rows of its own — the frame's one allocation, every byte written once — and once no one holds it,
    /// the cut writes over the last picture in place again, allocating nothing.
    @Test func aHeldPictureGetsNewRowsAndAnUnheldOneIsWrittenOver() throws {
        let console = try DisplayProgram.run(DisplayProgram.display(x: 0, y: 0, mode: DisplayProgram.width320)
            + DisplayProgram.fill(Self.red, x: 0, y: 0, width: 16, height: 1))
        func address(_ picture: PS1Picture?) -> UInt? { picture?.bytes.withUnsafeBufferPointer { UInt(bitPattern: $0.baseAddress) } }
        var held = try #require(console.picture)
        let heldAddress = try #require(address(held))
        console.runFrame()
        let cut = try #require(address(console.picture))
        #expect(cut != heldAddress, "new rows while the last picture is held")
        #expect(address(held) == heldAddress && held.frame == 2, "the held picture as it was")
        let same = held.bytes == console.picture?.bytes // one Bool: the same pixels, cut again
        #expect(same)
        held = try #require(console.picture) // now holding the new one, and the old one let go
        console.runFrame()
        #expect(address(console.picture) != cut, "new rows again, the held picture's kept")
        withExtendedLifetime(held) {}
        let unheld = try #require(address(console.picture))
        console.runFrame()
        #expect(address(console.picture) == unheld, "no one holds it: written over in place")
        #expect(console.picture?.frame == 5)
    }

    @Test func aPictureForPreviewsMustHoldItsRows() {
        #expect(PS1Picture(width: 2, height: 1, depth: .fifteenBit, bytes: [1, 2, 3, 4]) != nil)
        #expect(PS1Picture(width: 2, height: 1, depth: .twentyFourBit, bytes: [1, 2, 3, 4, 5, 6])?.bytesPerRow == 6)
        #expect(PS1Picture(width: 2, height: 1, depth: .fifteenBit, bytes: [1, 2, 3]) == nil)
        #expect(PS1Picture(width: 0, height: 1, depth: .fifteenBit, bytes: []) == nil)
        #expect(PS1Picture(width: 1, height: -1, depth: .fifteenBit, bytes: []) == nil)
    }
}
