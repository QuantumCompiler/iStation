// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessR3000A
import SupportMIPS
import Testing

/// A program built in code that draws by DMA, as a game does (psx-spx, "DMA Channels", "GPU Render
/// Polygon Commands", "GPU Render Rectangle Commands", "GPU Rendering Attributes"): down channel 2 in
/// block mode (sync mode 1) a fill and a texture's upload, then down a linked list (sync mode 2) the
/// rendering attributes, a Gouraud-shaded triangle, a textured rectangle and a semi-transparent quad;
/// then it idles. After a few frames, every halfword of VRAM is what the test works out (8a's second
/// acceptance criterion).
///
/// The expected VRAM is built here from psx-spx's rules and the rasterizer's documented ones
/// (`GPURasterizer.swift`'s comments), never from the GPU's output. The primitives are chosen so each
/// pixel has a closed form: axis-aligned shapes, flat colours, and a right triangle without dithering,
/// whose weights are simple.
@Suite struct GPUProgramTests {
    // MARK: - Words

    /// A vertex or size word: Y in the upper half and X in the lower.
    static func xy(_ x: Int, _ y: Int) -> UInt32 { UInt32(y & 0xFFFF) << 16 | UInt32(x & 0xFFFF) }

    /// A colour, 8 bits a channel; its word puts red in the low byte and blue in the high (psx-spx).
    struct Color {
        var red: Int
        var green: Int
        var blue: Int
        var word: UInt32 { UInt32(blue) << 16 | UInt32(green) << 8 | UInt32(red) }
    }

    /// 8 bits a channel as VRAM keeps them: psx-spx's 15-bit BGR, each channel's low 3 bits dropped.
    static func bgr15(_ red: Int, _ green: Int, _ blue: Int) -> UInt16 {
        UInt16((blue >> 3) << 10 | (green >> 3) << 5 | red >> 3)
    }

    /// A 15-bit halfword's channels widened to 8 bits, each shifted up 3, as the rasterizer reads a
    /// texel or a semi-transparent pixel's background.
    static func widened(_ pixel: UInt16) -> Color {
        Color(red: Int(pixel & 0x1F) << 3, green: Int((pixel >> 5) & 0x1F) << 3, blue: Int((pixel >> 10) & 0x1F) << 3)
    }

    // MARK: - The scene

    /// GP0(E5h)'s drawing offset, added to every vertex and rectangle.
    static let offsetX = 16, offsetY = 8

    /// The fill under everything: (0, 0) to (127, 63), in 80h 40h 20h.
    static let background = Color(red: 0x80, green: 0x40, blue: 0x20)

    /// The texture, 8 × 4 15-bit texels uploaded to (512, 0), GP0(E1h)'s page 8: red U + V + 1, green
    /// U, blue V, so no texel is 0000h (transparent) and none has bit 15 (semi-transparent).
    static func texel(_ u: Int, _ v: Int) -> UInt16 { UInt16(v << 10 | u << 5 | (u + v + 1)) }

    /// The shaded triangle's corners, before the offset: (0, 0), (16, 0) and (0, 16).
    static let triangleSide = 16
    static let corners = [
        Color(red: 0xF0, green: 0x10, blue: 0x80),
        Color(red: 0x20, green: 0xE0, blue: 0x40),
        Color(red: 0x08, green: 0x60, blue: 0xF8),
    ]

    /// The textured rectangle: 8 × 4 at (40, 0) before the offset, texcoord (0, 0), its texels modulated
    /// by this colour.
    static let rectangleColor = Color(red: 0x40, green: 0x80, blue: 0xFF)

    /// The semi-transparent quad: (44, 2) to (60, 12) before the offset, over the rectangle's right half
    /// and the fill, blended B + F (GP0(E1h)'s mode 1).
    static let quadColor = Color(red: 0x40, green: 0x80, blue: 0xC0)

    /// Channel 2's block mode: a block's words, and the fill's 3 and the upload's 3 + 16 padded with
    /// NOPs (GP0(00h)) to whole blocks.
    static let blockSize = 8

    static var blockWords: [UInt32] {
        var words: [UInt32] = [0x0200_0000 | background.word, xy(0, 0), xy(128, 64)]
        words += [0xA000_0000, xy(512, 0), xy(8, 4)]
        for v in 0..<4 {
            for u in stride(from: 0, to: 8, by: 2) { words.append(UInt32(texel(u + 1, v)) << 16 | UInt32(texel(u, v))) }
        }
        while words.count % blockSize != 0 { words.append(0) }
        return words
    }

    /// The linked list's packets: the rendering attributes, an empty packet, which psx-spx's DMA steps
    /// past, and the three primitives, in the order they draw.
    static var packets: [[UInt32]] {
        // GP0(E1h): page 8 (X 512, Y 0), 15-bit texels (bits 7–8 = 2), semi-transparency mode 1 (bits 5–6),
        // no dithering. GP0(E3h) and (E4h): the drawing area (0, 0) to (255, 127).
        let attributes: [UInt32] = [
            0xE100_0000 | 8 | 1 << 5 | 2 << 7, 0xE300_0000, 0xE400_0000 | 127 << 10 | 255,
            0xE500_0000 | UInt32(offsetY) << 11 | UInt32(offsetX),
        ]
        let side = triangleSide
        // GP0(30h): each vertex's colour, then its position.
        let triangle = [0x3000_0000 | corners[0].word, xy(0, 0), corners[1].word, xy(side, 0), corners[2].word, xy(0, side)]
        // GP0(64h): a modulated textured rectangle of a variable size — position, texcoord, size.
        let rectangle = [0x6400_0000 | rectangleColor.word, xy(40, 0), 0, xy(8, 4)]
        // GP0(2Ah): a flat semi-transparent quad, vertices 1–3 and 2–4 its two triangles.
        let quad = [0x2A00_0000 | quadColor.word, xy(44, 2), xy(60, 2), xy(44, 12), xy(60, 12)]
        return [attributes, [], triangle, rectangle, quad]
    }

    /// Where the program's data sits in RAM, as DMA addresses: after its code, at its origin + 1000h and
    /// + 2000h.
    static let blockAddress: UInt32 = 0x0001_1000
    static let listAddress: UInt32 = 0x0001_2000

    /// `packets` as a linked list at `address`: each packet's header holds its length in the top byte and
    /// the next header's address below, and the last's is FFFFFFh, the end marker (psx-spx).
    static func linkedList(at address: UInt32) -> [UInt32] {
        var words: [UInt32] = []
        for (index, packet) in packets.enumerated() {
            let next = index == packets.count - 1 ? 0xFF_FFFF : address + UInt32(words.count + 1 + packet.count) * 4
            words.append(UInt32(packet.count) << 24 | next)
            words += packet
        }
        return words
    }

    // MARK: - The program

    /// `value` into `register`, in two instructions.
    static func load(_ register: UInt32, _ value: UInt32) -> [UInt32] {
        [MIPS.lui(register, Int(value >> 16)), MIPS.ori(register, register, Int(value & 0xFFFF))]
    }

    /// Channel 2 started with MADR, BCR and CHCR (0x1F8010A0–A8, s0 0x1F800000), then CHCR polled until
    /// its bit 24 clears, the transfer done (psx-spx).
    static func transfer(madr: UInt32, bcr: UInt32, chcr: UInt32) -> [UInt32] {
        load(t0, madr) + [MIPS.sw(t0, 0x10A0, s0)] + load(t0, bcr) + [MIPS.sw(t0, 0x10A4, s0)]
            + load(t0, chcr) + [MIPS.sw(t0, 0x10A8, s0)]
            + [MIPS.lw(t0, 0x10A8, s0), MIPS.lui(t1, 0x0100), MIPS.and(t0, t0, t1), MIPS.bne(t0, zero, -4), MIPS.nop]
    }

    /// The program and its data, as the PS-EXE's text: its code at the origin, the block's words 1000h
    /// on and the linked list 2000h on.
    static var text: [UInt32] {
        var code: [UInt32] = [MIPS.lui(s0, 0x1F80)]
        // GP1(04h): DMA's direction, CPU to GP0 (psx-spx); then DPCR's bit 11, the GPU's channel on.
        code += load(t0, 0x0400_0002) + [MIPS.sw(t0, 0x1814, s0)]
        code += [MIPS.lw(t0, 0x10F0, s0), MIPS.nop, MIPS.ori(t0, t0, 0x800), MIPS.sw(t0, 0x10F0, s0)]
        // Block mode: from RAM (bit 0), sync mode 1 (bits 9–10), started (bit 24).
        let blocks = UInt32(blockWords.count / blockSize)
        code += transfer(madr: blockAddress, bcr: blocks << 16 | UInt32(blockSize), chcr: 0x0100_0201)
        // The linked list: sync mode 2, BCR unused.
        code += transfer(madr: listAddress, bcr: 0, chcr: 0x0100_0401)
        code += printing("idle") + halt
        func padded(_ words: [UInt32]) -> [UInt32] { words + Array(repeating: 0, count: 0x400 - words.count) }
        return padded(code) + padded(blockWords) + linkedList(at: listAddress)
    }

    // MARK: - VRAM worked out

    /// VRAM after the program, from psx-spx's rules, each primitive applied over what came before it in
    /// the list.
    static var expectedVRAM: [UInt16] {
        var vram = [UInt16](repeating: 0, count: 1024 * 512)
        func set(_ x: Int, _ y: Int, _ value: UInt16) { vram[y * 1024 + x] = value }

        // The fill: X and the width already multiples of 16; each channel's low 3 bits dropped, bit 15 0.
        for y in 0..<64 {
            for x in 0..<128 { set(x, y, bgr15(background.red, background.green, background.blue)) }
        }
        // The upload: the halfwords as sent, row by row.
        for v in 0..<4 {
            for u in 0..<8 { set(512 + u, v, texel(u, v)) }
        }
        // The triangle (0, 0), (N, 0), (0, N), N = 16. By the top-left rule its top edge (y = 0) and left
        // edge (x = 0) are drawn and the edge between (N, 0) and (0, N) isn't: its pixels are those with
        // x + y < N. A channel is the plane through its corners' values, stepped as SwanStation's recorded
        // VRAM shows (`GPURasterizerTests.planeValue`): about (c0 (N − x − y) + c1 x + c2 y) / N, rounded
        // to nearest. Not dithered: GP0(E1h)'s bit 9 is clear.
        let side = triangleSide
        for y in 0..<side {
            for x in 0..<side where x + y < side {
                func channel(_ c0: Int, _ c1: Int, _ c2: Int) -> Int {
                    GPURasterizerTests.planeValue([(0, 0, c0), (side, 0, c1), (0, side, c2)], x, y)
                }
                let (c0, c1, c2) = (corners[0], corners[1], corners[2])
                set(offsetX + x, offsetY + y, bgr15(channel(c0.red, c1.red, c2.red), channel(c0.green, c1.green, c2.green), channel(c0.blue, c1.blue, c2.blue)))
            }
        }
        // The rectangle: texel (u, v) at (x + u, y + v), each channel modulated as psx-spx gives it,
        // texel × colour / 80h, saturated at FFh; a rectangle never dithers, and bit 15 is the texel's, 0.
        func modulated(_ texel: Int, _ color: Int) -> Int { min(texel * color / 0x80, 0xFF) }
        for v in 0..<4 {
            for u in 0..<8 {
                let channels = widened(texel(u, v)), color = rectangleColor
                set(offsetX + 40 + u, offsetY + v, bgr15(modulated(channels.red, color.red), modulated(channels.green, color.green), modulated(channels.blue, color.blue)))
            }
        }
        // The quad: (44, 2) to (60, 12), its right column and bottom row outside, its two halves drawing
        // each pixel once; mode 1, B + F, each channel saturated at FFh over the background widened.
        for y in (offsetY + 2)..<(offsetY + 12) {
            for x in (offsetX + 44)..<(offsetX + 60) {
                let back = widened(vram[y * 1024 + x]), front = quadColor
                set(x, y, bgr15(min(back.red + front.red, 0xFF), min(back.green + front.green, 0xFF), min(back.blue + front.blue, 0xFF)))
            }
        }
        return vram
    }

    // MARK: - The run

    @Test func aProgramThatFillsUploadsAndDrawsByDMALeavesTheVRAMWorkedOut() {
        let machine = makeMachine()
        machine.load(makeEXE(Self.text))
        for _ in 0..<3 { machine.runFrame() }
        #expect(machine.tty == "idle") // the program ran to its end

        let vram = machine.bus.gpu.withVRAM { Array($0) }
        let expected = Self.expectedVRAM
        let wrong = vram.indices.filter { vram[$0] != expected[$0] }
        let first = wrong.first.map { index in
            "(\(index % 1024), \(index / 1024)): \(String(vram[index], radix: 16)), not \(String(expected[index], radix: 16))"
        }
        #expect(wrong.isEmpty, "\(wrong.count) halfwords differ, the first at \(first ?? "")")

        // Spot checks the worked-out VRAM holds, as psx-spx states them: the triangle's first corner is
        // its own colour, and the quad over the fill is 80h + 40h, 40h + 80h, 20h + C0h.
        #expect(vram[Self.offsetY * 1024 + Self.offsetX] == Self.bgr15(0xF0, 0x10, 0x80))
        #expect(vram[19 * 1024 + 75] == Self.bgr15(0xC0, 0xC0, 0xE0))
        #expect(vram[20 * 1024 + 75] == Self.bgr15(0x80, 0x40, 0x20)) // below the quad: its bottom row is out
    }
}
