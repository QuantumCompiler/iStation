// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// The CPU check's encodings (psx-spx's opcode tables), under the name the tests' assembler has.
private typealias MIPS = CPUCheck

/// The GPU bench: R3000A code built here, never Sony's, that runs from the reset vector of a 512 KB
/// image (`istation-run run --bios <image>`) and draws a screen of textured, Gouraud-shaded quads every
/// frame — 8a's frame-rate criterion, faster than 60 frames a second in istation-run's release build.
///
/// From the reset vector it sets the display up through GP1 (320 × 240, 15 bits a pixel, NTSC, on) and
/// GP0's rendering attributes (the texture page, dithering on, the drawing area the screen), and uploads
/// a 64 × 64 15-bit texture (GP0(A0h)). Then, once a frame:
/// - it draws 16 quads of 80 × 60 tiling the screen, each GP0(3Ch) — shaded, textured, modulated, so
///   dithered — its twelve words written to GP0's port (0x1F801810) from the image;
/// - every 64th frame, from the first, it reads the screen back into RAM at 0x80100000 (GP0(C0h), then
///   DMA channel 2 to RAM in 150 blocks of 256 words), so `--ram-dump` shows what was drawn;
/// - it waits for the vertical blank: I_STAT's bit 0 (0x1F801070), which the GPU's field end raises
///   (`GPU.tick`), polled with I_MASK 0 and SR's interrupts off, then acknowledged by writing FFFFFFFEh
///   to it, whose one 0 bit, bit 0, clears only that request (psx-spx).
enum GPUBench {
    static let base: UInt32 = 0xBFC0_0000

    /// Where the tables sit in the image, after the code.
    static let displayAt = 0x1000
    static let setupAt = 0x1100
    static let quadsAt = 0x4000

    /// Where the screen is read back to, as a DMA address: RAM's 0x80100000.
    static let readbackAddress: UInt32 = 0x0010_0000

    /// The screen: 320 × 240, tiled by 4 × 4 quads.
    static let width = 320, height = 240, columns = 4, rows = 4

    /// The texture, uploaded to (640, 0), GP0(E1h)'s page 10, 15 bits a texel: red U / 2, green V / 2,
    /// and blue an 8 × 8 checkerboard of 24 and 4, so no texel is 0000h (transparent) and none has bit 15.
    static let textureX = 640, textureSize = 64
    static let texturePage: UInt32 = 10 | 2 << 7

    static func texel(_ u: Int, _ v: Int) -> UInt16 {
        let blue = ((u >> 3) ^ (v >> 3)) & 1 != 0 ? 24 : 4
        return UInt16(blue << 10 | (v >> 1) << 5 | u >> 1)
    }

    static var image: [UInt8] {
        var image = [UInt8](repeating: 0, count: 0x8_0000)
        func put(_ words: [UInt32], at offset: Int) {
            for (index, word) in words.enumerated() {
                for byte in 0..<4 { image[offset + index * 4 + byte] = UInt8(truncatingIfNeeded: word >> (8 * UInt32(byte))) }
            }
        }
        let code = program()
        precondition(code.count * 4 <= displayAt && setupAt + setup.count * 4 <= quadsAt)
        put(code, at: 0)
        put(display, at: displayAt)
        put(setup, at: setupAt)
        put(quads, at: quadsAt)
        return image
    }

    // MARK: - The tables

    /// GP1's words (psx-spx, "GPU Display Control Commands"): the reset; 320 wide, 240 lines, NTSC,
    /// 15-bit, no interlace; the display area from (0, 0); the horizontal range 260h–C60h, 320 pixels of
    /// 8 video cycles; the vertical range 10h–100h, 240 lines; and the display on.
    static var display: [UInt32] {
        [0x0000_0000, 0x0800_0001, 0x0500_0000, 0x06C6_0260, 0x0704_0010, 0x0300_0000]
    }

    /// GP0's attributes (psx-spx, "GPU Rendering Attributes"), then the texture's upload: GP0(E1h) the
    /// page, dithering (bit 9) and drawing to the display area (bit 10); no texture window; the drawing
    /// area the screen; no offset; no mask bit; then GP0(A0h) to (640, 0), 64 × 64, two texels a word.
    static var setup: [UInt32] {
        var words: [UInt32] = [
            0xE100_0000 | texturePage | 1 << 9 | 1 << 10, 0xE200_0000, 0xE300_0000,
            0xE400_0000 | UInt32(height - 1) << 10 | UInt32(width - 1), 0xE500_0000, 0xE600_0000,
            0xA000_0000, UInt32(textureX), UInt32(textureSize) << 16 | UInt32(textureSize),
        ]
        for v in 0..<textureSize {
            for u in stride(from: 0, to: textureSize, by: 2) { words.append(UInt32(texel(u + 1, v)) << 16 | UInt32(texel(u, v))) }
        }
        return words
    }

    /// The frame's 16 quads, GP0(3Ch) each: for each vertex its colour, position and texcoord — the
    /// first's with the CLUT (unused at 15 bits), the second's with the page. Its corners (x, y),
    /// (x + 80, y), (x, y + 60) and (x + 80, y + 60), texcoords (0, 0) to (64, 64), so the texture
    /// stretches across the tile; the top-left corner 80h a channel, which leaves a texel as it is, and
    /// the others tinted by the tile's place.
    static var quads: [UInt32] {
        func rgb(_ red: Int, _ green: Int, _ blue: Int) -> UInt32 { UInt32(blue) << 16 | UInt32(green) << 8 | UInt32(red) }
        func xy(_ x: Int, _ y: Int) -> UInt32 { UInt32(y) << 16 | UInt32(x) }
        let tileWidth = width / columns, tileHeight = height / rows, size = textureSize
        var words: [UInt32] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let x = column * tileWidth, y = row * tileHeight, tile = row * columns + column
                words += [
                    0x3C00_0000 | rgb(0x80, 0x80, 0x80), xy(x, y), 0,
                    rgb(0xFF, 0x40 + 0x10 * column, 0x40), xy(x + tileWidth, y), texturePage << 16 | UInt32(size),
                    rgb(0x40, 0xFF, 0x40 + 0x10 * row), xy(x, y + tileHeight), UInt32(size) << 8,
                    rgb(0x40 + 0x08 * tile, 0x40, 0xFF), xy(x + tileWidth, y + tileHeight), UInt32(size) << 8 | UInt32(size),
                ]
            }
        }
        return words
    }

    // MARK: - The program

    /// `value` into `register`, in two instructions.
    static func load(_ register: UInt32, _ value: UInt32) -> [UInt32] {
        [MIPS.lui(register, Int(value >> 16)), MIPS.ori(register, register, Int(value & 0xFFFF))]
    }

    /// Writes the words from `offset` in the image, `count` of them, to the port at 0x1F80xxxx's `port`
    /// (s0 holds 0x1F800000), one load and one store a word; uses a0, a1 and t1.
    static func send(_ count: Int, from offset: Int, to port: Int) -> [UInt32] {
        let start = base + UInt32(offset), end = start + UInt32(count * 4)
        // The store comes a slot after the load, past its delay; the branch's delay slot is a nop.
        return load(MIPS.a0, start) + load(MIPS.a1, end) + [
            MIPS.lw(MIPS.t1, 0, MIPS.a0), MIPS.addiu(MIPS.a0, MIPS.a0, 4), MIPS.sw(MIPS.t1, port, MIPS.s0),
            MIPS.bne(MIPS.a0, MIPS.a1, -4), MIPS.nop,
        ]
    }

    static func program() -> [UInt32] {
        let (zero, t0, t1, s0, s1) = (MIPS.zero, MIPS.t0, MIPS.t1, MIPS.s0, MIPS.s1)
        // SR first, as a BIOS's first instructions write it: the cache not isolated, interrupts off.
        var p: [UInt32] = [MIPS.mtc0(zero, 12), MIPS.lui(s0, 0x1F80), MIPS.addu(s1, zero, zero)]
        p += send(display.count, from: displayAt, to: 0x1814)
        p += send(setup.count, from: setupAt, to: 0x1810)
        // DPCR's bit 11: the GPU's channel, 2, on, for the readback.
        p += [MIPS.lw(t0, 0x10F0, s0), MIPS.nop, MIPS.ori(t0, t0, 0x800), MIPS.sw(t0, 0x10F0, s0)]

        let frame = p.count
        p += send(quads.count, from: quadsAt, to: 0x1810)
        // Every 64th frame: the screen read back. The branch skips to the vertical blank's wait.
        let skip = p.count
        p += [MIPS.andi(t0, s1, 63), 0, MIPS.nop]
        // GP1(04h) 3, DMA's direction VRAM to CPU; GP0(C0h) from (0, 0), 320 × 240; then channel 2 to
        // RAM (CHCR bit 0 clear), sync mode 1, started, polled until CHCR's bit 24 clears.
        p += load(t0, 0x0400_0003) + [MIPS.sw(t0, 0x1814, s0)]
        p += load(t0, 0xC000_0000) + [MIPS.sw(t0, 0x1810, s0), MIPS.sw(zero, 0x1810, s0)]
        p += load(t0, UInt32(height) << 16 | UInt32(width)) + [MIPS.sw(t0, 0x1810, s0)]
        let blockSize = 256, blocks = width * height / 2 / blockSize
        p += load(t0, readbackAddress) + [MIPS.sw(t0, 0x10A0, s0)]
        p += load(t0, UInt32(blocks) << 16 | UInt32(blockSize)) + [MIPS.sw(t0, 0x10A4, s0)]
        p += load(t0, 0x0100_0200) + [MIPS.sw(t0, 0x10A8, s0)]
        p += [MIPS.lw(t0, 0x10A8, s0), MIPS.lui(t1, 0x0100), MIPS.and(t0, t0, t1), MIPS.bne(t0, zero, -4), MIPS.nop]

        // The vertical blank: I_STAT's bit 0 polled (a nop past the load's delay), then acknowledged — a
        // 0 bit written clears its request (psx-spx) — and the next frame.
        let wait = p.count
        p[skip + 1] = MIPS.bne(t0, zero, wait - (skip + 2))
        p += [MIPS.lw(t0, 0x1070, s0), MIPS.nop, MIPS.andi(t0, t0, 1), MIPS.beq(t0, zero, -4), MIPS.nop]
        p += [MIPS.addiu(t0, zero, -2), MIPS.sw(t0, 0x1070, s0), MIPS.addiu(s1, s1, 1)]
        p += [MIPS.beq(zero, zero, frame - (p.count + 1)), MIPS.nop]
        return p
    }
}
