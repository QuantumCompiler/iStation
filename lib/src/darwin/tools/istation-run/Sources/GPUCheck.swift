// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// The CPU check's encodings (psx-spx's opcode tables), under the name the tests' assembler has.
private typealias MIPS = CPUCheck

/// The GPU checks: two programs built here, never Sony's, each run from the reset vector of a 512 KB
/// image (`istation-run run --bios <image>`), for 8b's comparison of VRAM with ProjectPSX's and
/// SwanStation's. Each waits for the first vertical blank, then draws everything in its second frame —
/// a few hundred instructions, done well within it on every console, ProjectPSX's shorter frames
/// included — then idles in a loop, so each console's VRAM is empty in frame 0 and the same from
/// frame 1 on, whatever its frames' lengths.
///
/// From the reset vector a program writes SR (BEV alone, as at reset: ProjectPSX drops every store
/// until SR is first written); sets the display up through GP1 as the GPU bench does
/// (`GPUBench.display`: reset, 320 × 240, 15 bits a pixel, NTSC, on), which draws nothing into VRAM;
/// waits for the vertical blank as the bench does, polling I_STAT's bit 0; then sends its GP0 commands,
/// each one's words stored to GP0's port (0x1F801810) from code, never read from a table. Before a
/// command's first word it waits for GPUSTAT's bit 26, ready for a command (psx-spx, "GPU Status
/// Register"), so a console that models the GPU's time and its 16-word FIFO takes every word: no
/// command is longer than 16, and an upload's data streams behind its header. Last, it loops on one
/// branch, its interrupts off.
///
/// The wait is SwanStation's: there a program that reads GPUSTAT from the reset vector on sees its
/// first frame record come within a few thousand cycles, before the commands are sent (the 8b runs of
/// 2026-11-29, which counted the program's progress in RAM; without GPUSTAT reads that frame lasts as
/// long as the next). After the vertical blank its frames line up with the other consoles'.
///
/// - **`flat`** stays inside what all three consoles should do alike, colours whose low 3 bits are 0
///   and no mask bit: GP0(02h) fills (one unaligned, off the drawing area), GP0(A0h) uploading an 8 × 8
///   15-bit texture, GP0(80h) copying it, and GP0(60h)'s flat, opaque rectangles, one clipped by the
///   drawing area and one placed by the offset alone.
/// - **`drawn`** draws with dithering on (GP0(E1h) bit 9): Gouraud-shaded triangles (GP0(30h)), a
///   texture-blended triangle (GP0(24h)) and rectangle (GP0(64h)) from a 16 × 16 4-bit texture through a
///   16-entry CLUT, its entry 0 transparent, a semi-transparent quad over them (GP0(2Ah), B/2 + F/2),
///   lines (GP0(40h)), a shaded polyline (GP0(58h)), and a semi-transparent shaded triangle (GP0(32h)),
///   dithered and blended both, its colours equal, to show which of the two comes first.
enum GPUCheck {
    /// The two programs, by the names `gpu-check-image` takes.
    enum Program: String, CaseIterable {
        case flat
        case drawn
    }

    static let base: UInt32 = 0xBFC0_0000

    /// The program's 512 KB image: its code at the reset vector, the rest zero.
    static func image(_ program: Program) -> [UInt8] {
        var image = [UInt8](repeating: 0, count: 0x8_0000)
        for (index, word) in code(program).enumerated() {
            for byte in 0..<4 { image[index * 4 + byte] = UInt8(truncatingIfNeeded: word >> (8 * UInt32(byte))) }
        }
        return image
    }

    /// The commands a program sends, in order, each one's words with its command word first.
    static func commands(_ program: Program) -> [[UInt32]] {
        switch program {
        case .flat: flat
        case .drawn: drawn
        }
    }

    // MARK: - Words (psx-spx, "GPU Render Polygon Commands" and after)

    /// A vertex, position or size word: Y in the upper half and X in the lower, each 16 bits.
    static func xy(_ x: Int, _ y: Int) -> UInt32 { UInt32(UInt16(truncatingIfNeeded: y)) << 16 | UInt32(UInt16(truncatingIfNeeded: x)) }

    /// A colour, 8 bits a channel: red in the low byte, blue in the high.
    static func rgb(_ red: Int, _ green: Int, _ blue: Int) -> UInt32 { UInt32(blue) << 16 | UInt32(green) << 8 | UInt32(red) }

    /// A texcoord: U in bits 0–7, V in 8–15.
    static func uv(_ u: Int, _ v: Int) -> UInt32 { UInt32(v) << 8 | UInt32(u) }

    /// A 15-bit pixel from its three 5-bit channels, as VRAM holds it: red in bits 0–4, blue in 10–14.
    static func bgr15(_ red: Int, _ green: Int, _ blue: Int) -> UInt16 { UInt16(blue << 10 | green << 5 | red) }

    /// GP0(E1h)–(E6h): the texture page and its bits (`drawMode`), no texture window, the drawing area
    /// from (0, 0) to (319, 239) — the display's 320 × 240 — the drawing offset, and no mask bit set or
    /// checked.
    static func attributes(drawMode: UInt32, offsetX: Int, offsetY: Int) -> [[UInt32]] {
        [
            [0xE100_0000 | drawMode], [0xE200_0000],
            [0xE300_0000 | 0 << 10 | 0], [0xE400_0000 | 239 << 10 | 319], // Y in bits 10–18, X in 0–9

            [0xE500_0000 | UInt32(offsetY & 0x7FF) << 11 | UInt32(offsetX & 0x7FF)],
            [0xE600_0000],
        ]
    }

    /// Two halfwords to an upload's word, the first in the low half; an odd count's last padded with 0.
    static func words(_ halfwords: [UInt16]) -> [UInt32] {
        stride(from: 0, to: halfwords.count, by: 2).map { index in
            UInt32(index + 1 < halfwords.count ? halfwords[index + 1] : 0) << 16 | UInt32(halfwords[index])
        }
    }

    // MARK: - flat

    /// `flat`'s drawing offset: every rectangle lands 16 to the right of its coordinates and 8 below.
    static let flatOffsetX = 16, flatOffsetY = 8

    /// `flat`'s texture: 8 × 8 15-bit texels uploaded to (512, 0), red 31 − U − V, green 4U, blue 4V, so
    /// none is 0000h and none has bit 15.
    static let flatTexture = (x: 512, y: 0, size: 8)

    static func flatTexel(_ u: Int, _ v: Int) -> UInt16 { bgr15(31 - u - v, 4 * u, 4 * v) }

    /// Where the copy puts the texture: (208, 120), on the screen's fill.
    static let flatCopy = (x: 208, y: 120)

    /// `flat`'s rectangles, GP0(60h) each — opaque, untextured, variable size — before the offset: their
    /// position, size and colour (8 bits a channel, each a multiple of 8).
    static let flatRectangles: [(x: Int, y: Int, width: Int, height: Int, color: (Int, Int, Int))] = [
        (8, 8, 64, 32, (0xF8, 0x00, 0x00)),
        (80, 40, 48, 48, (0x00, 0xF8, 0x00)),
        (40, 100, 100, 2, (0x80, 0x40, 0xC0)),
        // Past the drawing area's right and bottom edges: only (296, 218) to (319, 239) is drawn.
        (280, 210, 64, 64, (0x00, 0x00, 0xF8)),
        // At (−8, −4), drawn at (8, 4) by the offset alone.
        (-8, -4, 8, 4, (0xF8, 0xF8, 0x00)),
    ]

    static var flat: [[UInt32]] {
        var commands = attributes(drawMode: 1 << 10, offsetX: flatOffsetX, offsetY: flatOffsetY)
        // The screen filled in red 10h, green 20h, blue 40h (2082h), then a fill at (330, 16), 40 × 32, in
        // F8h 80h 00h (021Fh): its X aligned down to 320 and its width up to 48, off the drawing area,
        // which doesn't clip a fill (psx-spx).
        commands += [[0x0200_0000 | rgb(0x10, 0x20, 0x40), xy(0, 0), xy(320, 240)]]
        commands += [[0x0200_0000 | rgb(0xF8, 0x80, 0x00), xy(330, 16), xy(40, 32)]]
        let texture = flatTexture
        let texels = (0..<texture.size).flatMap { v in (0..<texture.size).map { u in flatTexel(u, v) } }
        commands += [[0xA000_0000, xy(texture.x, texture.y), xy(texture.size, texture.size)] + words(texels)]
        commands += [[0x8000_0000, xy(texture.x, texture.y), xy(flatCopy.x, flatCopy.y), xy(texture.size, texture.size)]]
        for rectangle in flatRectangles {
            let (red, green, blue) = rectangle.color
            commands += [[0x6000_0000 | rgb(red, green, blue), xy(rectangle.x, rectangle.y), xy(rectangle.width, rectangle.height)]]
        }
        return commands
    }

    // MARK: - drawn

    /// `drawn`'s drawing offset: every vertex lands 8 to the right of its coordinates and 4 below.
    static let drawnOffsetX = 8, drawnOffsetY = 4

    /// GP0(E1h) for `drawn`: texture page 8 (X 512, Y 0), semi-transparency 0 (B/2 + F/2), 4-bit texels,
    /// dithering (bit 9) and drawing to the display area (bit 10). The textured triangle's page word
    /// carries the same bits: psx-spx has a polygon's page leave bits 9 and 10 as they are, and ProjectPSX
    /// takes them from it, so with them set every console keeps dithering on after it.
    static let drawnDrawMode: UInt32 = 8 | 1 << 9 | 1 << 10

    /// The 4-bit texture: 16 × 16 texels, 4 halfwords a row, at (512, 0), the page's origin; texel
    /// (U, V) is CLUT entry U XOR V, so its diagonal is entry 0, transparent.
    static let drawnTexture = (x: 512, y: 0, size: 16)

    static func drawnTexel(_ u: Int, _ v: Int) -> Int { (u ^ v) & 0xF }

    /// The CLUT: 16 entries at (576, 0), entry 0 0000h — transparent in a texture — and the others
    /// red 2i, green 31 − 2i, blue 5i mod 32, none with bit 15.
    static let drawnCLUT = (x: 576, y: 0)

    static func clutEntry(_ index: Int) -> UInt16 { index == 0 ? 0 : bgr15(2 * index, 31 - 2 * index, (5 * index) & 31) }

    /// The CLUT's attribute in a texcoord word's upper half: Y in bits 6–14, X / 16 in bits 0–5.
    static var drawnCLUTAttribute: UInt32 { UInt32(drawnCLUT.y) << 6 | UInt32(drawnCLUT.x / 16) }

    /// The dithered, blended triangle's colour: 41h, 86h and C5h, each a value where dithering before
    /// the blend and after it part at some of the table's places.
    static let drawnDitherBlendColor = rgb(0x41, 0x86, 0xC5)

    static var drawn: [[UInt32]] {
        var commands = attributes(drawMode: drawnDrawMode, offsetX: drawnOffsetX, offsetY: drawnOffsetY)
        // The screen filled in 10h a channel (0842h), the CLUT and the texture uploaded, and the texture
        // cache cleared (GP0(01h)) before anything reads them.
        commands += [[0x0200_0000 | rgb(0x10, 0x10, 0x10), xy(0, 0), xy(320, 240)]]
        commands += [[0xA000_0000, xy(drawnCLUT.x, drawnCLUT.y), xy(16, 1)] + words((0..<16).map(clutEntry))]
        let texture = drawnTexture
        let halfwords = (0..<texture.size).flatMap { v in
            (0..<texture.size / 4).map { column in
                (0..<4).reduce(UInt16(0)) { $0 | UInt16(drawnTexel(column * 4 + $1, v)) << (4 * $1) }
            }
        }
        commands += [[0xA000_0000, xy(texture.x, texture.y), xy(texture.size / 4, texture.size)] + words(halfwords)]
        commands += [[0x0100_0000]]

        // Two Gouraud-shaded triangles, dithered; the second runs past the drawing area's right edge.
        commands += [[
            0x3000_0000 | rgb(0xFF, 0x00, 0x00), xy(10, 10), rgb(0x00, 0xFF, 0x00), xy(150, 20), rgb(0x00, 0x00, 0xFF), xy(40, 120),
        ]]
        commands += [[
            0x3000_0000 | rgb(0xFF, 0xFF, 0x00), xy(160, 10), rgb(0x00, 0xFF, 0xFF), xy(330, 60), rgb(0xFF, 0x00, 0xFF), xy(200, 130),
        ]]
        // The texture-blended triangle, tinted, its 16 × 16 texels stretched over 80 × 80, dithered.
        let clut = drawnCLUTAttribute << 16, page = drawnDrawMode << 16
        commands += [[
            0x2400_0000 | rgb(0x60, 0xA0, 0xC0), xy(20, 140), clut | uv(0, 0), xy(100, 140), page | uv(15, 0), xy(20, 220), uv(0, 15),
        ]]
        // The textured rectangle, 16 × 16 at a texel a pixel, its tint 80h (the texels as they are); a
        // rectangle isn't dithered (psx-spx).
        commands += [[0x6400_0000 | rgb(0x80, 0x80, 0x80), xy(120, 150), clut | uv(0, 0), xy(16, 16)]]
        // The semi-transparent quad over the first triangle, the textured one and the rectangle.
        commands += [[0x2A00_0000 | rgb(0x00, 0x80, 0xFF), xy(60, 60), xy(180, 60), xy(60, 180), xy(180, 180)]]
        // Lines: across, down and on a slant.
        commands += [[0x4000_0000 | rgb(0xFF, 0xFF, 0xFF), xy(10, 230), xy(300, 230)]]
        commands += [[0x4000_0000 | rgb(0xFF, 0x80, 0x00), xy(310, 10), xy(310, 200)]]
        commands += [[0x4000_0000 | rgb(0x80, 0xFF, 0x80), xy(200, 140), xy(300, 170)]]
        // The shaded polyline: four vertices, then psx-spx's terminator.
        commands += [[
            0x5800_0000 | rgb(0xFF, 0x00, 0x00), xy(130, 200), rgb(0x00, 0xFF, 0x00), xy(180, 140),
            rgb(0x00, 0x00, 0xFF), xy(230, 210), rgb(0xFF, 0xFF, 0xFF), xy(290, 120), 0x5555_5555,
        ]]
        // A semi-transparent Gouraud-shaded triangle (GP0(32h)), its three colours the same, on the
        // screen's fill alone: dithered, as psx-spx dithers a shaded polygon, and blended (B/2 + F/2), so
        // whether the dither comes before the blend or after it shows in its pixels. Over the fill's 10h,
        // the two orders give different 5-bit values at half of the dither table's 16 places, a channel
        // or another; equal colours leave no interpolation to round.
        let color = drawnDitherBlendColor
        commands += [[
            0x3200_0000 | color, xy(262, 176), color, xy(306, 176), color, xy(262, 222),
        ]]
        return commands
    }

    // MARK: - The code

    /// `value` into `register`, in two instructions.
    static func load(_ register: UInt32, _ value: UInt32) -> [UInt32] {
        [MIPS.lui(register, Int(value >> 16)), MIPS.ori(register, register, Int(value & 0xFFFF))]
    }

    /// The program: SR, the display, the vertical blank, each command — its first word through the
    /// subroutine that waits for GPUSTAT's bit 26, the rest stored straight after it — then the idle
    /// loop and, after it, the subroutine. s0 holds 0x1F800000, s1 bit 26; t0 carries each word, t1
    /// GPUSTAT.
    static func code(_ program: Program) -> [UInt32] {
        let (zero, t0, t1, s0, s1, ra) = (MIPS.zero, MIPS.t0, MIPS.t1, MIPS.s0, MIPS.s1, MIPS.ra)
        var p: [UInt32] = [MIPS.lui(t1, 0x0040), MIPS.mtc0(t1, 12), MIPS.lui(s0, 0x1F80), MIPS.lui(s1, 0x0400)]
        for word in GPUBench.display { p += load(t0, word) + [MIPS.sw(t0, 0x1814, s0)] }
        // The first vertical blank, as the bench waits for it: I_STAT's bit 0 acknowledged — a 0 bit
        // written clears its request (psx-spx) — polled until it is raised (a nop past the load's
        // delay), and acknowledged again. GPUSTAT isn't read before it.
        p += [MIPS.addiu(t0, zero, -2), MIPS.sw(t0, 0x1070, s0)]
        p += [MIPS.lw(t1, 0x1070, s0), MIPS.nop, MIPS.andi(t1, t1, 1), MIPS.beq(t1, zero, -4), MIPS.nop]
        p += [MIPS.sw(t0, 0x1070, s0)]
        var calls: [Int] = []
        for command in commands(program) {
            // The word's upper half, the call, and its lower half in the call's delay slot.
            p += [MIPS.lui(t0, Int(command[0] >> 16))]
            calls.append(p.count)
            p += [0, MIPS.ori(t0, t0, Int(command[0] & 0xFFFF))]
            for word in command.dropFirst() { p += load(t0, word) + [MIPS.sw(t0, 0x1810, s0)] }
        }
        p += [MIPS.beq(zero, zero, -1), MIPS.nop] // the idle loop

        // The subroutine: GPUSTAT polled until bit 26 is set (a nop past the load's delay), then t0 to GP0,
        // stored in the return's delay slot.
        let subroutine = base + UInt32(p.count) * 4
        p += [MIPS.lw(t1, 0x1814, s0), MIPS.nop, MIPS.and(t1, t1, s1), MIPS.beq(t1, zero, -4), MIPS.nop]
        p += [MIPS.jr(ra), MIPS.sw(t0, 0x1810, s0)]
        for call in calls { p[call] = MIPS.jal(subroutine) }
        return p
    }
}
