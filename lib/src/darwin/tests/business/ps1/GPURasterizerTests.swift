// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessR3000A
import Testing

/// GP0's draw commands: polygons, rectangles, lines and polylines, their textures and CLUTs, the texture
/// window, semi-transparency, the mask bit, the drawing area and offset, and dithering (psx-spx, "GPU
/// Render Polygon Commands", "GPU Render Line Commands", "GPU Render Rectangle Commands", "GPU Rendering
/// Attributes"). Every word goes through the bus at 0x1F801810, and VRAM is read back through
/// `GPU.withVRAM(_:)`.
///
/// Each expected pixel is worked out here from psx-spx's rules and from ProjectPSX's top-left rule, which
/// the decision of 2026-11-29 keeps: a pixel, at its whole coordinate, is drawn when it is inside each
/// edge of its triangle, or on one that is a top or a left edge.
@Suite struct GPURasterizerTests {
    let bus = makeMachine().bus

    func gp0(_ words: UInt32...) throws { try gp0(words) }

    func gp0(_ words: [UInt32]) throws {
        for word in words { try bus.store32(0x1F80_1810, word) }
    }

    func pixel(_ x: Int, _ y: Int) -> UInt16 { bus.gpu.withVRAM { $0[y * 1024 + x] } }

    func row(x: Int, y: Int, width: Int) -> [UInt16] { (x..<x + width).map { pixel($0, y) } }

    func column(x: Int, y: Int, height: Int) -> [UInt16] { (y..<y + height).map { pixel(x, $0) } }

    /// GP0(E3h) and (E4h): the drawing area, its corners inside it. After power-on it is the one pixel
    /// (0, 0), so every test sets it.
    func drawingArea(left: UInt32 = 0, top: UInt32 = 0, right: UInt32 = 1023, bottom: UInt32 = 511) throws {
        try gp0(0xE300_0000 | top << 10 | left, 0xE400_0000 | bottom << 10 | right)
    }

    /// GP0(E5h): the drawing offset, two signed 11-bit numbers.
    func drawingOffset(x: Int, y: Int) throws {
        try gp0(0xE500_0000 | UInt32(y & 0x7FF) << 11 | UInt32(x & 0x7FF))
    }

    /// GP0(A0h) and its halfwords, two to a word.
    func upload(x: Int, y: Int, width: Int, height: Int, _ pixels: [UInt16]) throws {
        try gp0(0xA000_0000, UInt32(y) << 16 | UInt32(x), UInt32(height) << 16 | UInt32(width))
        var index = 0
        while index < pixels.count {
            let high = index + 1 < pixels.count ? pixels[index + 1] : 0
            try gp0(UInt32(high) << 16 | UInt32(pixels[index]))
            index += 2
        }
    }

    /// GP0(02h): a fill, X a multiple of 16.
    func fill(x: Int, y: Int, width: Int, height: Int, _ color: UInt32) throws {
        try gp0(0x0200_0000 | color, UInt32(y) << 16 | UInt32(x), UInt32(height) << 16 | UInt32(width))
    }

    /// A vertex word: Y in the upper half and X in the lower, each signed.
    static func xy(_ x: Int, _ y: Int) -> UInt32 { UInt32(y & 0xFFFF) << 16 | UInt32(x & 0xFFFF) }

    /// A colour word's 24 bits, red in the low byte and blue in the high (psx-spx).
    static func rgb(_ red: Int, _ green: Int, _ blue: Int) -> UInt32 {
        UInt32(blue) << 16 | UInt32(green) << 8 | UInt32(red)
    }

    /// 8 bits a channel as VRAM keeps them: psx-spx's 15-bit BGR, each channel's low 3 bits dropped.
    static func bgr15(_ red: Int, _ green: Int, _ blue: Int) -> UInt16 {
        UInt16((blue >> 3) << 10 | (green >> 3) << 5 | red >> 3)
    }

    /// A texcoord word: the CLUT or the page in the upper half, then V and U.
    static func uv(_ u: Int, _ v: Int, _ upper: UInt32 = 0) -> UInt32 { upper << 16 | UInt32(v) << 8 | UInt32(u) }

    static let white = rgb(0xF8, 0xF8, 0xF8)
    static let white15: UInt16 = 0x7FFF
    static let red = rgb(0xF8, 0, 0)
    static let red15: UInt16 = 0x001F

    // MARK: - Textures

    // Three pages, at GP0(E1h)'s page numbers 10, 11 and 12 (X 640, 704 and 768, Y 0), each with its
    // texels in row 0; two CLUTs, at (0, 480) and (0, 481).
    static let page4: UInt32 = 10
    static let page8: UInt32 = 11 | 1 << 7
    static let page15: UInt32 = 12 | 2 << 7
    static let clut4: UInt32 = 480 << 6
    static let clut8: UInt32 = 481 << 6
    /// The 4-bit page's first eight indices, and the CLUT's sixteen colours: index 0's is 1234h, which
    /// draws, and index 3's 0000h, which psx-spx says is transparent.
    static let indices4 = [1, 2, 0, 3, 4, 5, 6, 7]
    static let colors4: [UInt16] = [0x1234, 0x0001, 0x0020, 0x0000, 0x7C00, 0x83E0, 0x001F, 0x7FFF]
        + Array(repeating: 0x5555, count: 8)
    /// The 8-bit page's first four indices, and the CLUT's 256 colours.
    static let indices8 = [1, 0, 200, 3]
    static let colors8: [UInt16] = (0..<256).map { index in
        switch index {
        case 0: 0x4321
        case 1: 0x0011
        case 3: 0x0000
        case 200: 0x6655
        default: 0x0C63
        }
    }
    /// The 15-bit page's first four texels.
    static let texels15: [UInt16] = [0x001F, 0x0000, 0x83E0, 0x7C00]
    /// What each page's first row draws, U by U, as psx-spx reads it: a 4-bit index is a halfword's
    /// nibble, the lowest first, an 8-bit one its byte, each looked up in its CLUT.
    static let expected4 = indices4.map { colors4[$0] }
    static let expected8 = indices8.map { colors8[$0] }
    /// The background the textured primitives draw over: 10h, 20h, 30h.
    static let background15 = bgr15(0x10, 0x20, 0x30)

    func loadTextures() throws {
        // Four 4-bit indices to a halfword, the first in bits 0–3; two 8-bit ones, the first in 0–7.
        let halfwords4 = stride(from: 0, to: 8, by: 4).map { start in
            (0..<4).reduce(UInt16(0)) { $0 | UInt16(Self.indices4[start + $1]) << ($1 * 4) }
        }
        try upload(x: 640, y: 0, width: 2, height: 1, halfwords4)
        try upload(x: 704, y: 0, width: 2, height: 1, [UInt16(Self.indices8[0] | Self.indices8[1] << 8), UInt16(Self.indices8[2] | Self.indices8[3] << 8)])
        try upload(x: 768, y: 0, width: 4, height: 1, Self.texels15)
        try upload(x: 0, y: 480, width: 16, height: 1, Self.colors4)
        try upload(x: 0, y: 481, width: 256, height: 1, Self.colors8)
        try fill(x: 192, y: 96, width: 64, height: 96, Self.rgb(0x10, 0x20, 0x30))
    }

    /// Where a texel draws, the background where it's 0000h.
    static func drawn(_ texels: [UInt16]) -> [UInt16] { texels.map { $0 == 0 ? background15 : $0 } }

    // MARK: - Polygons

    @Test func aFlatTrianglesPixelsFollowTheTopLeftRule() throws {
        try drawingArea()
        // GP0(20h): (0, 0), (10, 0), (0, 10). Its top edge (y = 0) and its left edge (x = 0) are drawn and
        // its bottom-right edge (x + y = 10) isn't, so its pixels are those with x + y < 10.
        try gp0(0x2000_0000 | Self.rgb(0xF8, 0x80, 0x08), Self.xy(0, 0), Self.xy(10, 0), Self.xy(0, 10))
        // The same triangle wound the other way, 100 pixels right, draws the same pixels.
        try gp0(0x2000_0000 | Self.rgb(0xF8, 0x80, 0x08), Self.xy(100, 0), Self.xy(100, 10), Self.xy(110, 0))
        let color = Self.bgr15(0xF8, 0x80, 0x08)
        for y in 0..<12 {
            for x in 0..<12 {
                let expected: UInt16 = x + y < 10 ? color : 0
                #expect(pixel(x, y) == expected, "(\(x), \(y))")
                #expect(pixel(100 + x, y) == expected, "(\(100 + x), \(y))")
            }
        }
    }

    @Test func twoTrianglesSharingAnEdgeAndAQuadsHalvesMeetWithoutAGapOrAnOverlap() throws {
        try drawingArea()
        try gp0(0xE100_0020) // semi-transparency 1, B + F: over black, a pixel drawn twice reads 2, once 1
        let grey = Self.rgb(8, 8, 8)
        let once = Self.bgr15(8, 8, 8)
        // GP0(22h) twice, sharing x + y = 10: (0, 0), (10, 0), (0, 10), whose bottom-right edge it is, and
        // (10, 0), (0, 10), (10, 10), whose top-left edge it is. Together they draw the square once.
        try gp0(0x2200_0000 | grey, Self.xy(0, 0), Self.xy(10, 0), Self.xy(0, 10))
        try gp0(0x2200_0000 | grey, Self.xy(10, 0), Self.xy(0, 10), Self.xy(10, 10))
        // GP0(2Ah), the same square as a quad, 20 pixels down: psx-spx's triangles of vertices 1–3 and 2–4.
        try gp0(0x2A00_0000 | grey, Self.xy(0, 20), Self.xy(10, 20), Self.xy(0, 30), Self.xy(10, 30))
        for y in 0..<12 {
            for x in 0..<12 {
                let expected: UInt16 = x < 10 && y < 10 ? once : 0
                #expect(pixel(x, y) == expected, "(\(x), \(y))")
                #expect(pixel(x, 20 + y) == expected, "(\(x), \(20 + y))")
            }
        }
        // A skewed convex quad: no pixel drawn twice, and each row one unbroken run, which a gap along
        // the diagonal its halves share would break.
        try gp0(0x2A00_0000 | grey, Self.xy(100, 40), Self.xy(109, 41), Self.xy(102, 50), Self.xy(113, 52))
        var drawnRows = 0
        for y in 38..<56 {
            let line = row(x: 96, y: y, width: 24)
            #expect(line.allSatisfy { $0 == 0 || $0 == once }, "row \(y)")
            guard let first = line.firstIndex(of: once), let last = line.lastIndex(of: once) else { continue }
            #expect(line[first...last].allSatisfy { $0 == once }, "row \(y)")
            drawnRows += 1
        }
        // Rows 41–51: row 40 holds only the top vertex, on an edge running down and right, which is no
        // top edge, and row 52 only the bottom one, at the lower right.
        #expect(drawnRows == 11)
    }

    @Test func aGouraudTriangleInterpolatesItsCornersColours() throws {
        try drawingArea()
        // GP0(30h): red at (0, 0), green at (30, 0), blue at (0, 30). Each channel is the plane through
        // its corners, stepped as `planeValue` steps it: about Σ colour × weight / 900, rounded to nearest,
        // where each corner's weight is its opposite edge's function (30x, 30y, 900 − 30x − 30y).
        try gp0(0x3000_0000 | Self.rgb(0xF8, 0, 0), Self.xy(0, 0), Self.rgb(0, 0xF8, 0), Self.xy(30, 0), Self.rgb(0, 0, 0xF8), Self.xy(0, 30))
        #expect(pixel(0, 0) == Self.bgr15(0xF8, 0, 0)) // a corner: its own colour
        #expect(pixel(10, 10) == Self.bgr15(83, 83, 83)) // the centre: 248 × 300 / 900 each, 82.7
        #expect(pixel(29, 0) == Self.bgr15(8, 240, 0)) // 248 × 30 / 900 and 248 × 870 / 900, 239.7
        #expect(pixel(0, 29) == Self.bgr15(8, 0, 240))
        #expect(pixel(15, 0) == Self.bgr15(124, 124, 0)) // halfway along the top: 248 × 450 / 900
        #expect(pixel(30, 0) == 0) // the right corner is on the bottom-right edge
    }

    /// The weights, out of 30, of a quad's four corners at (`u`, `v`) from its first: the quad is the square
    /// (0, 0), (30, 0), (0, 30), (30, 30), drawn as psx-spx's triangles of vertices 1–3 and 2–4. By the
    /// top-left rule the first covers u + v < 30: its left and top edges are drawn and its diagonal isn't.
    /// The second covers u + v ≥ 30 with u and v below 30: its diagonal, running up, is a left edge, and its
    /// right and bottom edges aren't drawn. Each corner's weight is its opposite edge's function, out of 900,
    /// twice a half's area: in the first 900 − 30(u + v), 30u and 30v; in the second 900 − 30v for vertex 2,
    /// 900 − 30u for 3 and 30(u + v) − 900 for 4. Each is divided by 30 here.
    static func quadWeights(_ u: Int, _ v: Int) -> [Int] {
        u + v < 30 ? [30 - u - v, u, v, 0] : [0, 30 - v, 30 - u, u + v - 30]
    }

    /// A value at (`u`, `v`) of a quad that has `corners` at its four vertices: each weighted by
    /// `quadWeights`, summed, and rounded down, as a colour channel or a texcoord is.
    static func quadValue(_ corners: [Int], _ u: Int, _ v: Int) -> Int {
        zip(corners, quadWeights(u, v)).reduce(0) { $0 + $1.0 * $1.1 } / 30
    }

    @Test func aShadedQuadsSecondTriangleTakesItsFourthVertexsColour() throws {
        try drawingArea()
        // GP0(38h): red at (0, 0), green at (30, 0), blue at (0, 30) and grey F0h at (30, 30), each colour
        // word before its vertex's.
        let corners = [[0xF0, 0, 0], [0, 0xF0, 0], [0, 0, 0xF0], [0xF0, 0xF0, 0xF0]]
        try gp0(
            0x3800_0000 | Self.rgb(0xF0, 0, 0), Self.xy(0, 0), Self.rgb(0, 0xF0, 0), Self.xy(30, 0),
            Self.rgb(0, 0, 0xF0), Self.xy(0, 30), Self.rgb(0xF0, 0xF0, 0xF0), Self.xy(30, 30)
        )
        for y in 0..<40 {
            for x in 0..<40 {
                var expected: UInt16 = 0
                if x < 30 && y < 30 {
                    let channels = (0..<3).map { channel in Self.quadValue(corners.map { $0[channel] }, x, y) }
                    expected = Self.bgr15(channels[0], channels[1], channels[2])
                }
                #expect(pixel(x, y) == expected, "(\(x), \(y))")
            }
        }
        #expect(pixel(0, 0) == Self.bgr15(0xF0, 0, 0)) // the first corner: its own colour
        #expect(pixel(10, 10) == Self.bgr15(80, 80, 80)) // the first half: 240 × 10 / 30 each
        #expect(pixel(15, 15) == Self.bgr15(0, 120, 120)) // the diagonal, in the second half: 240 × 15 / 30
        // Beside the fourth vertex: its 28 of 30, the second's and the third's 1 each.
        #expect(pixel(29, 29) == Self.bgr15(224, 232, 232))
    }

    // MARK: - Textures

    @Test func texturedRectanglesRead4And8And15BitTexelsThroughTheirCLUTs() throws {
        try drawingArea()
        try loadTextures()
        // GP0(E1h) picks the page; GP0(65h), a raw textured rectangle of a variable size, reads its first
        // row from texcoord (0, 0), through the CLUT its texcoord word names.
        try gp0(0xE100_0000 | Self.page4)
        try gp0(0x6500_0000, Self.xy(200, 100), Self.uv(0, 0, Self.clut4), 1 << 16 | 8)
        try gp0(0xE100_0000 | Self.page8)
        try gp0(0x6500_0000, Self.xy(200, 110), Self.uv(0, 0, Self.clut8), 1 << 16 | 4)
        try gp0(0xE100_0000 | Self.page15)
        try gp0(0x6500_0000, Self.xy(200, 120), Self.uv(0, 0), 1 << 16 | 4)
        #expect(row(x: 200, y: 100, width: 9) == Self.drawn(Self.expected4) + [Self.background15])
        #expect(row(x: 200, y: 110, width: 5) == Self.drawn(Self.expected8) + [Self.background15])
        #expect(row(x: 200, y: 120, width: 5) == Self.drawn(Self.texels15) + [Self.background15])
        // GP0(6Dh), 1 × 1, at U 2: the 4-bit page's third index is 0, whose colour, 1234h, draws.
        try gp0(0xE100_0000 | Self.page4)
        try gp0(0x6D00_0000, Self.xy(220, 100), Self.uv(2, 0, Self.clut4))
        #expect(pixel(220, 100) == 0x1234)
    }

    @Test func texturedTrianglesRead4And8And15BitTexelsThroughTheirCLUTs() throws {
        try drawingArea()
        try loadTextures()
        // GP0(25h), a raw textured triangle: (x, y) at texcoord (0, 0) with the CLUT, (x + 16, y) at (16, 0)
        // with the page, (x, y + 16) at (0, 16). U's weight is (x + 16, y)'s, 16 × (px − x) of 256, so along
        // the top row U is px − x and V is 0.
        func triangle(y: Int, clut: UInt32, page: UInt32) throws {
            try gp0(0x2500_0000, Self.xy(200, y), Self.uv(0, 0, clut), Self.xy(216, y), Self.uv(16, 0, page), Self.xy(200, y + 16), Self.uv(0, 16))
        }
        try triangle(y: 130, clut: Self.clut4, page: Self.page4)
        try triangle(y: 150, clut: Self.clut8, page: Self.page8)
        try triangle(y: 170, clut: 0, page: Self.page15)
        #expect(row(x: 200, y: 130, width: 8) == Self.drawn(Self.expected4))
        #expect(row(x: 200, y: 150, width: 4) == Self.drawn(Self.expected8))
        #expect(row(x: 200, y: 170, width: 4) == Self.drawn(Self.texels15))
    }

    /// A 64 × 64 texture on the 15-bit page, each texel its own: V × 64 + U + 1, never 0000h, bit 15 clear.
    static func numbered64(_ u: Int, _ v: Int) -> UInt16 { UInt16(v * 64 + u + 1) }

    @Test func aTexturedQuadsSecondTriangleReadsItsFourthVertexsTexcoord() throws {
        try drawingArea()
        let texture = (0..<64).flatMap { v in (0..<64).map { u in Self.numbered64(u, v) } }
        try upload(x: 768, y: 0, width: 64, height: 64, texture)
        // The square of `quadWeights`, its texcoords (0, 0), (30, 0) with the 15-bit page, (0, 30) and
        // (60, 60). The first half's U and V are u and v; the fourth vertex's (60, 60), off the plane of the
        // other three, makes the second half's 2u + v − 30 and u + 2v − 30, whole at every pixel.
        let us = [0, 30, 0, 60], vs = [0, 0, 30, 60]
        func expectedTexel(_ x: Int, _ y: Int) -> UInt16 {
            Self.numbered64(Self.quadValue(us, x, y), Self.quadValue(vs, x, y))
        }
        // GP0(2Ch), modulated by 80h, which leaves a texel as it is (psx-spx), from (0, 100).
        try gp0(
            0x2C00_0000 | Self.rgb(0x80, 0x80, 0x80), Self.xy(0, 100), Self.uv(0, 0), Self.xy(30, 100),
            Self.uv(30, 0, Self.page15), Self.xy(0, 130), Self.uv(0, 30), Self.xy(30, 130), Self.uv(60, 60)
        )
        // GP0(3Ch), shaded too, a colour a corner, from (100, 100).
        let colors = [[0x80, 0x40, 0xC0], [0x40, 0xC0, 0x80], [0xC0, 0x80, 0x40], [0xFF, 0x20, 0x80]]
        let words = colors.map { Self.rgb($0[0], $0[1], $0[2]) }
        try gp0(
            0x3C00_0000 | words[0], Self.xy(100, 100), Self.uv(0, 0),
            words[1], Self.xy(130, 100), Self.uv(30, 0, Self.page15),
            words[2], Self.xy(100, 130), Self.uv(0, 30),
            words[3], Self.xy(130, 130), Self.uv(60, 60)
        )
        for y in 0..<36 {
            for x in 0..<36 {
                let inside = x < 30 && y < 30
                #expect(pixel(x, 100 + y) == (inside ? expectedTexel(x, y) : 0), "2Ch (\(x), \(100 + y))")
                var shaded: UInt16 = 0
                if inside {
                    // psx-spx's modulation, texel × colour / 128 a channel, saturated at FFh.
                    let texel = expectedTexel(x, y)
                    let texels = [Int(texel & 0x1F) << 3, Int((texel >> 5) & 0x1F) << 3, Int((texel >> 10) & 0x1F) << 3]
                    // Each half's colour is its plane's (`planeValue`): vertices 1–3 for u + v < 30, 2–4 after.
                    let corners = [(0, 0), (30, 0), (0, 30), (30, 30)]
                    let half = x + y < 30 ? [0, 1, 2] : [1, 2, 3]
                    let channels = (0..<3).map { channel in
                        let color = Self.planeValue(half.map { (corners[$0].0, corners[$0].1, colors[$0][channel]) }, x, y)
                        return min(texels[channel] * color / 128, 255)
                    }
                    shaded = Self.bgr15(channels[0], channels[1], channels[2])
                }
                #expect(pixel(100 + x, 100 + y) == shaded, "3Ch (\(100 + x), \(100 + y))")
            }
        }
        #expect(pixel(10, 105) == 0x014B) // the first half: U 10, V 5, 5 × 64 + 10 + 1
        #expect(pixel(20, 125) == 0x0A24) // the second: U 35, V 40, where the first's plane would read 20, 25
        #expect(pixel(29, 129) == 0x0E7A) // beside the fourth vertex: U 57, V 57
    }

    @Test func texel0000hIsTransparentWhateverItsIndex() throws {
        try drawingArea()
        try loadTextures()
        // psx-spx: colour 0000h is fully transparent. The 4-bit CLUT's index 3 holds it, and index 0 holds
        // 1234h: the index doesn't matter, the colour does. A 15-bit texel of 0000h is transparent too.
        try gp0(0xE100_0000 | Self.page4)
        try gp0(0x6D00_0000, Self.xy(230, 100), Self.uv(3, 0, Self.clut4)) // index 3: 0000h
        try gp0(0x6D00_0000, Self.xy(231, 100), Self.uv(2, 0, Self.clut4)) // index 0: 1234h
        try gp0(0xE100_0000 | Self.page15)
        try gp0(0x6D00_0000, Self.xy(232, 100), Self.uv(1, 0)) // 0000h
        // A blended texel of 0000h is transparent too, whatever the colour it would be modulated by.
        try gp0(0x6C00_0000 | Self.white, Self.xy(233, 100), Self.uv(1, 0))
        #expect(row(x: 230, y: 100, width: 4) == [Self.background15, 0x1234, Self.background15, Self.background15])
    }

    @Test func aRawTextureDrawsItsTexelsAndABlendedOneModulatesThem() throws {
        try drawingArea()
        // Two 15-bit texels of 10h a channel (80h widened), the first with bit 15 set.
        try upload(x: 768, y: 16, width: 2, height: 1, [0xC210, 0x4210])
        try gp0(0xE100_0000 | Self.page15)
        let color = Self.rgb(0x40, 0x80, 0xFF)
        // psx-spx's modulation: texel × colour / 128 a channel, saturated at FFh, so 80h leaves the texel
        // as it was and FFh nearly doubles it; bit 15 is the texel's.
        func modulated(_ texel: UInt16) -> UInt16 {
            let red = Int(texel & 0x1F) << 3, green = Int((texel >> 5) & 0x1F) << 3, blue = Int((texel >> 10) & 0x1F) << 3
            return Self.bgr15(min(red * 0x40 / 128, 255), min(green * 0x80 / 128, 255), min(blue * 0xFF / 128, 255)) | texel & 0x8000
        }
        // GP0(64h), blended, and GP0(65h), raw, each 2 × 1 from texcoord (0, 16).
        try gp0(0x6400_0000 | color, Self.xy(300, 100), Self.uv(0, 16), 1 << 16 | 2)
        try gp0(0x6500_0000 | color, Self.xy(300, 101), Self.uv(0, 16), 1 << 16 | 2)
        #expect(row(x: 300, y: 100, width: 2) == [modulated(0xC210), modulated(0x4210)])
        #expect(row(x: 300, y: 100, width: 2) == [0xFE08, 0x7E08]) // 40h, 80h, FFh: 8, 16, 31
        #expect(row(x: 300, y: 101, width: 2) == [0xC210, 0x4210])
        // GP0(24h) and (25h), the same as triangles: (300, y) at (0, 16), (316, y) at (16, 16), (300, y + 16)
        // at (0, 32), so the top row's U is x − 300 and its V 16.
        try gp0(0x2400_0000 | color, Self.xy(300, 110), Self.uv(0, 16), Self.xy(316, 110), Self.uv(16, 16, Self.page15), Self.xy(300, 126), Self.uv(0, 32))
        try gp0(0x2500_0000 | color, Self.xy(300, 130), Self.uv(0, 16), Self.xy(316, 130), Self.uv(16, 16, Self.page15), Self.xy(300, 146), Self.uv(0, 32))
        #expect(row(x: 300, y: 110, width: 2) == [modulated(0xC210), modulated(0x4210)])
        #expect(row(x: 300, y: 130, width: 2) == [0xC210, 0x4210])
    }

    /// Rows 8–11 of the 15-bit page: (row << 5) | (U + 1) at each of U 0–31, never 0000h.
    func loadNumberedTexture() throws {
        let texels = (0..<4).flatMap { row in (0..<32).map { UInt16(row << 5 | ($0 + 1)) } }
        try upload(x: 768, y: 8, width: 32, height: 4, texels)
    }

    @Test func theTextureWindowRepeatsPartOfThePage() throws {
        try drawingArea()
        try loadNumberedTexture()
        try gp0(0xE100_0000 | Self.page15)
        // psx-spx: texcoord = (texcoord AND NOT (mask × 8)) OR ((offset AND mask) × 8). GP0(E2h): mask X
        // 1 and offset X 1, so U's bit 3 is always set and U 0–15 reads 8–15 twice.
        try gp0(0xE200_0000 | 1 << 10 | 1)
        try gp0(0x6500_0000, Self.xy(0, 100), Self.uv(0, 8), 1 << 16 | 16)
        let mask = 1, offset = 1
        let windowed: [UInt16] = (0..<16).map { (u: Int) in UInt16((u & ~(mask * 8) | (offset & mask) * 8) + 1) }
        #expect(row(x: 0, y: 100, width: 16) == windowed)
        // Mask X 2 and offset X 0: U's bit 4 is cleared, so U 16–31 reads 0–15.
        try gp0(0xE200_0000 | 2)
        try gp0(0x6500_0000, Self.xy(0, 101), Self.uv(16, 8), 1 << 16 | 16)
        let cleared: [UInt16] = (16..<32).map { (u: Int) in UInt16((u & ~16) + 1) }
        #expect(row(x: 0, y: 101, width: 16) == cleared)
        // And on a triangle: mask Y 1 and offset Y 1, V's bit 3 set, so V 8 reads row 8 either way and a
        // texcoord V of 0 reads it too. The top row's U is x, as before.
        try gp0(0xE200_0000 | 1 << 15 | 1 << 5)
        try gp0(0x2500_0000, Self.xy(0, 110), Self.uv(0, 0), Self.xy(16, 110), Self.uv(16, 0, Self.page15), Self.xy(0, 126), Self.uv(0, 16))
        #expect(row(x: 0, y: 110, width: 4) == [1, 2, 3, 4])
    }

    @Test func aTexturedRectangleFlipsWhereE1hsBits12And13Ask() throws {
        try drawingArea()
        try loadNumberedTexture()
        // psx-spx: the flips step a rectangle's texcoords down rather than up, on the v2 GPU GP1(10h)
        // reports. X: from U 8, 4 across, reads U 8, 7, 6 and 5 of row 8.
        try gp0(0xE100_0000 | Self.page15 | 1 << 12)
        try gp0(0x6500_0000, Self.xy(400, 0), Self.uv(8, 8), 1 << 16 | 4)
        #expect(row(x: 400, y: 0, width: 4) == [9, 8, 7, 6])
        // Y: from V 11, 3 down, reads rows 11, 10 and 9.
        try gp0(0xE100_0000 | Self.page15 | 1 << 13)
        try gp0(0x6500_0000, Self.xy(400, 10), Self.uv(0, 11), 3 << 16 | 1)
        let rows: [UInt16] = [1 << 5 | 1, 2 << 5 | 1, 3 << 5 | 1] // U 0 of rows 9, 10 and 11
        #expect(column(x: 400, y: 10, height: 3) == rows.reversed())
        // Unflipped, the same rectangle reads 9, 10 and 11.
        try gp0(0xE100_0000 | Self.page15)
        try gp0(0x6500_0000, Self.xy(410, 10), Self.uv(0, 9), 3 << 16 | 1)
        #expect(column(x: 410, y: 10, height: 3) == rows)
    }

    @Test func aTexturedPolygonsPageLeavesE1hsRectangleFlips() throws {
        try drawingArea()
        try loadNumberedTexture()
        // GP0(E1h): page 0 and both flips. GP0(25h), a raw textured triangle, then sets the 15-bit page;
        // psx-spx: a polygon's page sets E1h's bits 0–8 and 11 and leaves 12 and 13, where ProjectPSX's
        // would clear them.
        try gp0(0xE100_0000 | 1 << 12 | 1 << 13)
        try gp0(0x2500_0000, Self.xy(600, 0), Self.uv(0, 8), Self.xy(604, 0), Self.uv(4, 8, Self.page15), Self.xy(600, 4), Self.uv(0, 12))
        // So GP0(65h), 4 × 3 from texcoord (8, 11), reads the polygon's page flipped both ways: U 8, 7, 6 and
        // 5 of rows 11, 10 and 9, each texel (V − 8) << 5 | (U + 1).
        try gp0(0x6500_0000, Self.xy(400, 0), Self.uv(8, 11), 3 << 16 | 4)
        for line in 0..<3 {
            let v = 11 - line
            let expected = (0..<4).map { column in UInt16((v - 8) << 5 | (8 - column + 1)) }
            #expect(row(x: 400, y: line, width: 4) == expected, "row \(line)")
        }
    }

    // MARK: - Semi-transparency and the mask bit

    @Test func eachSemiTransparencyModeBlendsOverTheBackground() throws {
        try drawingArea()
        // A background of 80h a channel: 16 in 5 bits, read back as 16 × 8 = 128.
        try fill(x: 0, y: 200, width: 64, height: 4, Self.rgb(0x80, 0x80, 0x80))
        let front = (red: 0x40, green: 0xC0, blue: 0xF8), back = 128
        // psx-spx's modes, each channel saturated to 0–FFh: B/2 + F/2, B + F, B − F, B + F/4.
        let blends: [(Int, Int) -> Int] = [{ ($0 + $1) / 2 }, { min($0 + $1, 255) }, { max($0 - $1, 0) }, { min($0 + $1 / 4, 255) }]
        for (mode, blend) in blends.enumerated() {
            // GP0(E1h)'s bits 5–6 pick the mode; GP0(62h), a semi-transparent rectangle, 4 × 4.
            try gp0(0xE100_0000 | UInt32(mode) << 5)
            try gp0(0x6200_0000 | Self.rgb(front.red, front.green, front.blue), Self.xy(16 * mode, 200), 4 << 16 | 4)
            let expected = Self.bgr15(blend(back, front.red), blend(back, front.green), blend(back, front.blue))
            #expect(pixel(16 * mode, 200) == expected, "mode \(mode)")
            #expect(pixel(16 * mode + 3, 203) == expected, "mode \(mode)")
            #expect(pixel(16 * mode + 4, 200) == Self.bgr15(0x80, 0x80, 0x80), "mode \(mode)")
        }
        // The same modes on a triangle (GP0(22h)) and a line (GP0(42h)), mode 2 over the same background.
        try fill(x: 0, y: 210, width: 32, height: 16, Self.rgb(0x80, 0x80, 0x80))
        try gp0(0xE100_0000 | 2 << 5)
        try gp0(0x2200_0000 | Self.rgb(0x40, 0xC0, 0xF8), Self.xy(0, 210), Self.xy(8, 210), Self.xy(0, 218))
        try gp0(0x4200_0000 | Self.rgb(0x40, 0xC0, 0xF8), Self.xy(16, 210), Self.xy(20, 210))
        #expect(pixel(0, 210) == Self.bgr15(64, 0, 0))
        #expect(pixel(16, 210) == Self.bgr15(64, 0, 0))
    }

    @Test func aTexturedPixelBlendsOnlyWhereItsTexelsBit15IsSet() throws {
        try drawingArea()
        try fill(x: 0, y: 220, width: 16, height: 1, Self.rgb(0x80, 0x80, 0x80))
        try upload(x: 768, y: 16, width: 2, height: 1, [0xC210, 0x4210])
        // B + F; GP0(67h), a raw, semi-transparent, textured rectangle: 128 + 128 saturates at 255 where
        // bit 15 is set, and the other texel is drawn as it is (psx-spx).
        try gp0(0xE100_0000 | Self.page15 | 1 << 5)
        try gp0(0x6700_0000, Self.xy(0, 220), Self.uv(0, 16), 1 << 16 | 2)
        #expect(row(x: 0, y: 220, width: 2) == [0x8000 | Self.bgr15(255, 255, 255), 0x4210])
    }

    @Test func theMaskBitIsCheckedBeforeDrawingAndSetWhileDrawing() throws {
        try drawingArea()
        for y in [300, 310, 320] { try upload(x: 5, y: y, width: 1, height: 1, [0x8001]) }
        // GP0(E6h)'s bit 1: a pixel whose bit 15 is set isn't drawn over, by a rectangle, a triangle or a
        // line (psx-spx: the mask setting affects all rendering commands).
        try gp0(0xE600_0002)
        try gp0(0x6000_0000 | Self.red, Self.xy(0, 300), 1 << 16 | 10)
        try gp0(0x2000_0000 | Self.red, Self.xy(0, 310), Self.xy(20, 310), Self.xy(0, 320))
        try gp0(0x4000_0000 | Self.red, Self.xy(0, 320), Self.xy(10, 320))
        for y in [300, 310, 320] {
            #expect(row(x: 3, y: y, width: 4) == [Self.red15, Self.red15, 0x8001, Self.red15], "row \(y)")
        }
        // Bit 0: every pixel drawn gets bit 15, whatever the primitive (psx-spx).
        try gp0(0xE600_0001)
        try gp0(0x6000_0000 | Self.red, Self.xy(0, 330), 1 << 16 | 2)
        try gp0(0x2000_0000 | Self.red, Self.xy(0, 340), Self.xy(4, 340), Self.xy(0, 344))
        try gp0(0x4000_0000 | Self.red, Self.xy(0, 350), Self.xy(1, 350))
        for y in [330, 340, 350] {
            #expect(row(x: 0, y: y, width: 2) == [0x801F, 0x801F], "row \(y)")
        }
        // Both: drawn over only where bit 15 is clear, setting it there.
        try gp0(0xE600_0003)
        try gp0(0x6000_0000 | Self.white, Self.xy(4, 300), 1 << 16 | 2)
        #expect(row(x: 4, y: 300, width: 3) == [0xFFFF, 0x8001, Self.red15])
        // Bit 0 clear: an untextured pixel's bit 15 is 0 (psx-spx), a flat polygon's too.
        try gp0(0xE600_0000)
        try gp0(0x2000_0000 | Self.white, Self.xy(0, 360), Self.xy(4, 360), Self.xy(0, 364))
        try gp0(0xE600_0002)
        try gp0(0x2000_0000 | Self.red, Self.xy(0, 360), Self.xy(4, 360), Self.xy(0, 364))
        #expect(pixel(0, 360) == Self.red15) // drawn over: the white wasn't masked
    }

    // MARK: - The drawing area and offset

    @Test func theDrawingAreaClipsEveryPrimitiveItsCornersIncluded() throws {
        // psx-spx: GP0(E3h) and (E4h)'s corners are inside the area. A rectangle, 32 × 32 from (0, 0)...
        try drawingArea(left: 10, top: 10, right: 19, bottom: 19)
        try gp0(0x6000_0000 | Self.white, Self.xy(0, 0), 32 << 16 | 32)
        // ...a triangle covering (100, 0) to (139, 39) in part...
        try drawingArea(left: 110, top: 10, right: 119, bottom: 19)
        try gp0(0x2000_0000 | Self.white, Self.xy(100, 0), Self.xy(140, 0), Self.xy(100, 40))
        // ...and two lines across the area.
        try drawingArea(left: 210, top: 10, right: 219, bottom: 19)
        try gp0(0x4000_0000 | Self.white, Self.xy(200, 15), Self.xy(230, 15))
        try gp0(0x4000_0000 | Self.white, Self.xy(214, 0), Self.xy(214, 30))
        for y in 0..<32 {
            for x in 0..<32 {
                let inside = (10...19).contains(x) && (10...19).contains(y)
                #expect(pixel(x, y) == (inside ? Self.white15 : 0), "rectangle (\(x), \(y))")
                #expect(pixel(100 + x, y) == (inside ? Self.white15 : 0), "triangle (\(100 + x), \(y))")
                let onLine = inside && (y == 15 || x == 14)
                #expect(pixel(200 + x, y) == (onLine ? Self.white15 : 0), "lines (\(200 + x), \(y))")
            }
        }
    }

    @Test func theDrawingOffsetMovesEveryPrimitive() throws {
        try drawingArea()
        try drawingOffset(x: 100, y: 50)
        try gp0(0x6000_0000 | Self.white, Self.xy(0, 0), 2 << 16 | 4) // (100, 50) to (103, 51)
        try gp0(0x2000_0000 | Self.white, Self.xy(10, 0), Self.xy(14, 0), Self.xy(10, 4)) // from (110, 50)
        try gp0(0x4000_0000 | Self.white, Self.xy(20, 0), Self.xy(23, 0)) // (120, 50) to (123, 50)
        #expect(row(x: 99, y: 50, width: 6) == [0, Self.white15, Self.white15, Self.white15, Self.white15, 0])
        #expect(row(x: 100, y: 51, width: 4) == Array(repeating: Self.white15, count: 4))
        #expect(pixel(100, 52) == 0)
        #expect(row(x: 109, y: 50, width: 6) == [0, Self.white15, Self.white15, Self.white15, Self.white15, 0])
        #expect(row(x: 119, y: 50, width: 6) == [0, Self.white15, Self.white15, Self.white15, Self.white15, 0])
        #expect(pixel(0, 0) == 0)
        // A negative offset moves the other way.
        try drawingOffset(x: -10, y: -5)
        try gp0(0x6800_0000 | Self.red, Self.xy(20, 10)) // 1 × 1 at (10, 5)
        #expect(pixel(10, 5) == Self.red15)
    }

    @Test func aPolygonWiderThan1024OrTallerThan512IsntDrawn() throws {
        try drawingArea()
        // ProjectPSX's limits (`:530`), which the decision of 2026-11-29 keeps: 2047 wide, then 513 tall.
        try gp0(0x2000_0000 | Self.white, Self.xy(-1024, 0), Self.xy(1023, 0), Self.xy(0, 10))
        try gp0(0x2000_0000 | Self.white, Self.xy(0, 0), Self.xy(10, 0), Self.xy(0, 513))
        // A quad whose second triangle, (10, 100), (−10, 110), (1023, 110), is too wide draws its first.
        try gp0(0x2800_0000 | Self.white, Self.xy(0, 100), Self.xy(10, 100), Self.xy(-10, 110), Self.xy(1023, 110))
        #expect(pixel(0, 100) == Self.white15)
        #expect(pixel(20, 109) == 0)
        try fill(x: 0, y: 100, width: 16, height: 16, 0) // the first triangle's pixels cleared
        #expect(bus.gpu.withVRAM { $0.allSatisfy { $0 == 0 } })
        // 1024 wide is within ProjectPSX's limit, though psx-spx gives 1023: it is drawn.
        try gp0(0x2000_0000 | Self.white, Self.xy(-512, 0), Self.xy(512, 0), Self.xy(-512, 4))
        #expect(pixel(0, 0) == Self.white15)
    }

    // MARK: - Lines

    @Test func aLineDrawsBothEndsStepping() throws {
        try drawingArea()
        // GP0(40h) from (2, 3) to (12, 8): 10 across and 5 down, a pixel a column, its row stepping when
        // its error passes half a pixel (ProjectPSX's Bresenham, `:715–743`): y = 3 + (5i + 5) / 10.
        try gp0(0x4000_0000 | Self.white, Self.xy(2, 3), Self.xy(12, 8))
        // From (30, 0) to (33, 9): steeper, a pixel a row, x = 30 + (3i + 4) / 9.
        try gp0(0x4000_0000 | Self.white, Self.xy(30, 0), Self.xy(33, 9))
        for y in 0..<12 {
            for x in 0..<40 {
                let shallow = (2...12).contains(x) && y == 3 + (5 * (x - 2) + 5) / 10
                let steep = (0...9).contains(y) && x == 30 + (3 * y + 4) / 9
                #expect(pixel(x, y) == (shallow || steep ? Self.white15 : 0), "(\(x), \(y))")
            }
        }
        #expect(pixel(2, 3) == Self.white15)
        #expect(pixel(12, 8) == Self.white15) // psx-spx: unlike a polygon's, a line's last pixel is drawn
        #expect(pixel(33, 9) == Self.white15)
    }

    @Test func aShadedLineStepsItsColourFromEndToEnd() throws {
        try drawingArea()
        // GP0(50h) from (0, 20), black, to (10, 20), C8h 64h 32h: pixel i is i/10 of the way.
        try gp0(0x5000_0000, Self.xy(0, 20), Self.rgb(0xC8, 0x64, 0x32), Self.xy(10, 20))
        #expect(pixel(0, 20) == 0)
        #expect(pixel(5, 20) == Self.bgr15(100, 50, 25)) // the midpoint, half of each
        #expect(pixel(10, 20) == Self.bgr15(0xC8, 0x64, 0x32))
        // A flat line is its colour throughout.
        try gp0(0x4000_0000 | Self.rgb(0x18, 0x28, 0x38), Self.xy(0, 30), Self.xy(4, 30))
        #expect(row(x: 0, y: 30, width: 6) == Array(repeating: Self.bgr15(0x18, 0x28, 0x38), count: 5) + [0])
    }

    @Test func aLineWhoseEndsMeetDrawsOnePixelInItsFirstColour() throws {
        try drawingArea()
        // psx-spx: "the GPU will draw a 1x1 rectangle ... using the colour of the first vertex".
        try gp0(0x5000_0000 | Self.red, Self.xy(40, 40), Self.rgb(0, 0xF8, 0), Self.xy(40, 40))
        #expect(pixel(40, 40) == Self.red15)
        #expect([pixel(39, 40), pixel(41, 40), pixel(40, 39), pixel(40, 41)] == [0, 0, 0, 0])
    }

    @Test func aPolylineDrawsEachSegmentToItsTerminator() throws {
        try drawingArea()
        // GP0(48h): (0, 40) to (5, 40) to (5, 45), then 55555555h.
        try gp0(0x4800_0000 | Self.white, Self.xy(0, 40), Self.xy(5, 40), Self.xy(5, 45), 0x5555_5555)
        for y in 38..<48 {
            for x in 0..<8 {
                let onIt = (y == 40 && x <= 5) || (x == 5 && (40...45).contains(y))
                #expect(pixel(x, y) == (onIt ? Self.white15 : 0), "(\(x), \(y))")
            }
        }
        // GP0(58h), shaded: red at (20, 40), green at (24, 40), blue at (24, 44); each vertex its colour.
        try gp0(0x5800_0000 | Self.red, Self.xy(20, 40), Self.rgb(0, 0xF8, 0), Self.xy(24, 40), Self.rgb(0, 0, 0xF8), Self.xy(24, 44), 0x5555_5555)
        #expect(pixel(20, 40) == Self.red15)
        #expect(pixel(24, 40) == Self.bgr15(0, 0xF8, 0))
        #expect(pixel(24, 44) == Self.bgr15(0, 0, 0xF8))
        #expect(pixel(24, 42) == Self.bgr15(0, 0x7C, 0x7C)) // halfway down the second segment
        // GP0 is back to commands after the terminator.
        try gp0(0x6800_0000 | Self.red, Self.xy(30, 40))
        #expect(pixel(30, 40) == Self.red15)
    }

    // MARK: - Dithering

    /// psx-spx's dither offsets, by row (Y AND 3) and column (X AND 3), in VRAM's coordinates.
    static let ditherOffsets = [[-4, 0, -3, 1], [2, -2, 3, -1], [-3, 1, -4, 0], [3, -1, 2, -2]]

    /// psx-spx: the offset is added to the 8-bit channel, saturated to 0–FFh, then the low 3 bits go.
    static func dithered(_ value: Int, _ x: Int, _ y: Int) -> UInt16 {
        let channel = min(max(value + ditherOffsets[y & 3][x & 3], 0), 255)
        return bgr15(channel, channel, channel)
    }

    @Test func aShadedTriangleDithersWhereE1hsBit9AsksAndOnlyThen() throws {
        try drawingArea()
        let grey = Self.rgb(0x60, 0x60, 0x60)
        // GP0(30h) with every corner 60h, 12 × 8: each pixel is 60h before its dither, so a negative
        // offset takes it to 11 and the rest leave it at 12.
        try gp0(0xE100_0200)
        try gp0(0x3000_0000 | grey, Self.xy(0, 0), grey, Self.xy(32, 0), grey, Self.xy(0, 32))
        try gp0(0xE100_0000)
        try gp0(0x3000_0000 | grey, Self.xy(100, 0), grey, Self.xy(132, 0), grey, Self.xy(100, 32))
        for y in 0..<8 {
            for x in 0..<8 {
                #expect(pixel(x, y) == Self.dithered(0x60, x, y), "dithered (\(x), \(y))")
                #expect(pixel(100 + x, y) == Self.bgr15(0x60, 0x60, 0x60), "undithered (\(100 + x), \(y))")
            }
        }
        // Saturation: a corner of FFh with offset +3 stays FFh, and 00h with −4 stays 00h.
        try gp0(0xE100_0200)
        let full = Self.rgb(0xFF, 0xFF, 0xFF)
        try gp0(0x3000_0000 | full, Self.xy(200, 0), full, Self.xy(232, 0), full, Self.xy(200, 32))
        try gp0(0x3000_0000, Self.xy(300, 0), 0, Self.xy(332, 0), 0, Self.xy(300, 32))
        #expect(pixel(202, 1) == Self.white15) // +3
        #expect(pixel(300, 0) == 0) // −4
    }

    @Test func psxSpxSaysWhichPrimitivesDither() throws {
        try drawingArea()
        // A 15-bit texel of 12 a channel, 96 widened: modulated by 80h it stays 96, which dithers to 11 or
        // 12, as the shaded triangle's 60h does.
        try upload(x: 768, y: 24, width: 16, height: 8, Array(repeating: 0x318C, count: 128))
        try gp0(0xE100_0200 | Self.page15)
        let grey = Self.rgb(0x60, 0x60, 0x60), neutral = Self.rgb(0x80, 0x80, 0x80)
        func texturedTriangle(_ opcode: UInt32, x: Int) throws {
            try gp0(opcode << 24 | neutral, Self.xy(x, 100), Self.uv(0, 24), Self.xy(x + 32, 100), Self.uv(15, 24, Self.page15), Self.xy(x, 132), Self.uv(0, 24))
        }
        // psx-spx: a polygon dithers only when Gouraud-shaded or modulated, a line always (mono or
        // shaded), a rectangle never (modulated or not).
        try texturedTriangle(0x24, x: 0) // modulated: dithered
        try texturedTriangle(0x25, x: 100) // raw: not
        try gp0(0x2000_0000 | grey, Self.xy(200, 100), Self.xy(232, 100), Self.xy(200, 132)) // flat: not
        try gp0(0x6000_0000 | grey, Self.xy(300, 100), 8 << 16 | 8) // a rectangle: not
        try gp0(0x6400_0000 | neutral, Self.xy(400, 100), Self.uv(0, 24), 8 << 16 | 8) // modulated: not
        for y in 100..<104 { try gp0(0x4000_0000 | grey, Self.xy(500, y), Self.xy(507, y)) } // mono lines: dithered
        let flat = Self.bgr15(0x60, 0x60, 0x60)
        for y in 100..<104 {
            for x in 0..<8 {
                #expect(pixel(x, y) == Self.dithered(0x60, x, y), "modulated triangle (\(x), \(y))")
                #expect(pixel(100 + x, y) == 0x318C, "raw triangle (\(100 + x), \(y))")
                #expect(pixel(200 + x, y) == flat, "flat triangle (\(200 + x), \(y))")
                #expect(pixel(300 + x, y) == flat, "rectangle (\(300 + x), \(y))")
                #expect(pixel(400 + x, y) == 0x318C, "modulated rectangle (\(400 + x), \(y))")
                #expect(pixel(500 + x, y) == Self.dithered(0x60, 500 + x, y), "line (\(500 + x), \(y))")
            }
        }
    }

    // MARK: - VRAM's edges

    @Test func primitivesAtVRAMsEdgeClipOrWrapWithoutATrap() throws {
        try drawingArea()
        // A rectangle over the bottom-right corner is clipped by the drawing area, never wrapped.
        try gp0(0x6000_0000 | Self.white, Self.xy(1016, 504), 16 << 16 | 16)
        #expect(pixel(1016, 504) == Self.white15)
        #expect(pixel(1023, 511) == Self.white15)
        #expect(pixel(0, 0) == 0)
        #expect(pixel(7, 7) == 0)
        // A triangle and a line the offset pushes past the corner are clipped too.
        try drawingOffset(x: 1023, y: 511)
        try gp0(0x2000_0000 | Self.red, Self.xy(-4, -4), Self.xy(20, -4), Self.xy(-4, 20))
        try gp0(0x4000_0000 | Self.red, Self.xy(-2, 0), Self.xy(500, 0))
        #expect(pixel(1019, 507) == Self.red15)
        #expect(pixel(1023, 511) == Self.red15)
        #expect([pixel(0, 0), pixel(0, 511), pixel(1023, 0), pixel(0, 507)] == [0, 0, 0, 0])
        // A rectangle's position is 11 bits once its offset is added (ProjectPSX's `:801–802`): 1000 +
        // 1000 is −48, so 64 across it reaches X 15.
        try drawingOffset(x: 1000, y: 0)
        try gp0(0x6000_0000 | Self.white, Self.xy(1000, 300), 1 << 16 | 64)
        #expect(row(x: 0, y: 300, width: 17) == Array(repeating: Self.white15, count: 16) + [0])
        #expect(pixel(1023, 300) == 0)
        try drawingOffset(x: 0, y: 0)
        // A 15-bit page at (960, 256): U 64 is past VRAM's right edge, and reads X 0 (psx-spx's VRAM is
        // 1024 wide).
        try upload(x: 0, y: 256, width: 1, height: 1, [0x1234])
        try gp0(0xE100_0000 | 15 | 1 << 4 | 2 << 7)
        try gp0(0x6D00_0000, Self.xy(500, 400), Self.uv(64, 0))
        #expect(pixel(500, 400) == 0x1234)
        // A CLUT at X 1008: index 20 is past the edge, and reads X 4.
        try upload(x: 704, y: 40, width: 1, height: 1, [20])
        try upload(x: 4, y: 482, width: 1, height: 1, [0x0ABC])
        try gp0(0xE100_0000 | Self.page8)
        try gp0(0x6D00_0000, Self.xy(501, 400), Self.uv(0, 40, 482 << 6 | 63))
        #expect(pixel(501, 400) == 0x0ABC)
        // Every vertex at the 11-bit limits, the offset at its own: nothing traps.
        try drawingOffset(x: 1023, y: 1023)
        try gp0(0x3C00_0000, Self.xy(1023, 1023), Self.uv(255, 255, 0xFFFF), 0xFF_FFFF, Self.xy(-1024, 1023), Self.uv(255, 255, 0xFFFF), 0xFF_FFFF, Self.xy(1023, -1024), Self.uv(255, 255), 0xFF_FFFF, Self.xy(-1024, -1024), Self.uv(255, 255))
        try gp0(0x7C00_0000, Self.xy(1023, 1023), Self.uv(255, 255, 0xFFFF))
        try gp0(0x6000_0000, Self.xy(-1, -1), 0xFFFF_FFFF)
        try gp0(0x5000_0000, Self.xy(1023, 1023), 0xFF_FFFF, Self.xy(-1024, -1024))
    }

    // MARK: - SwanStation's recorded rules (8d)

    /// A triangle's value at (`x`, `y`) — a colour channel or a texcoord — as iStation reads it from
    /// SwanStation's recorded VRAM (8d, 2026-11-30; psx-spx gives no rounding rule): the value's steps
    /// across X and down Y, each the plane's slope in 12 fraction bits, rounded toward zero; then the
    /// value at the pixel stepped from the vertex with the least X — the later in the command's order where
    /// two share it — from that vertex's value plus a half, rounded down.
    static func planeValue(_ vertices: [(x: Int, y: Int, value: Int)], _ x: Int, _ y: Int) -> Int {
        let (a, b, c) = (vertices[0], vertices[1], vertices[2])
        let area = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        let stepX = (((b.value - a.value) * (c.y - a.y) - (c.value - a.value) * (b.y - a.y)) << 12) / area
        let stepY = (((c.value - a.value) * (b.x - a.x) - (b.value - a.value) * (c.x - a.x)) << 12) / area
        var base = vertices[0]
        for vertex in vertices.dropFirst() where vertex.x <= base.x { base = vertex }
        return (base.value << 12 + 1 << 11 + stepX * (x - base.x) + stepY * (y - base.y)) >> 12
    }

    @Test func aGouraudTrianglesColoursStepFromItsLeftmostVertexAsSwanStationsDo() throws {
        try drawingArea()
        // 8b's `drawn` program's first triangle, undithered: red at (10, 10), green at (150, 20) and blue
        // at (40, 120).
        let corners = [(x: 10, y: 10, color: [0xFF, 0, 0]), (x: 150, y: 20, color: [0, 0xFF, 0]), (x: 40, y: 120, color: [0, 0, 0xFF])]
        try gp0(0x3000_0000 | Self.rgb(0xFF, 0, 0), Self.xy(10, 10), Self.rgb(0, 0xFF, 0), Self.xy(150, 20), Self.rgb(0, 0, 0xFF), Self.xy(40, 120))
        // Two vertices sharing the least X, (200, 66) and (200, 13): the later, (200, 13), is the base.
        let tied = [(x: 200, y: 66, color: [184, 141, 88]), (x: 200, y: 13, color: [134, 109, 13]), (x: 234, y: 34, color: [99, 84, 158])]
        try gp0(0x3000_0000 | Self.rgb(184, 141, 88), Self.xy(200, 66), Self.rgb(134, 109, 13), Self.xy(200, 13), Self.rgb(99, 84, 158), Self.xy(234, 34))
        // Pixels SwanStation drew, read from its VRAM (2026-11-30): where 8a's barycentric weights,
        // rounded down, gave one step less in a channel, and where the base vertex's tie decides.
        #expect(pixel(19, 14) == 0x043D)
        #expect(pixel(23, 15) == 0x045C)
        #expect(pixel(205, 40) == 0x21F2)
        #expect(pixel(220, 35) == 0x398F)
        // And every pixel well inside each triangle by the rule.
        for (triangle, box) in [(corners, (10...150, 10...120)), (tied, (200...234, 13...66))] {
            for y in box.1 {
                for x in box.0 {
                    let inside = (0..<3).allSatisfy { index in
                        let (a, b) = (triangle[index], triangle[(index + 1) % 3])
                        let c = triangle[(index + 2) % 3]
                        let edge = (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)
                        let side = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
                        return edge * side > 0
                    }
                    guard inside else { continue }
                    let channels = (0..<3).map { channel in
                        min(max(Self.planeValue(triangle.map { ($0.x, $0.y, $0.color[channel]) }, x, y), 0), 255)
                    }
                    #expect(pixel(x, y) == Self.bgr15(channels[0], channels[1], channels[2]), "(\(x), \(y))")
                }
            }
        }
    }

    /// A 64 × 64 15-bit texture whose texel names its texcoord: U in red and green's bit 0, V in green's
    /// bits 1–4 and blue's bits 0–1, and blue's bit 4 set so none is 0000h.
    static func texcoordTexel(_ u: Int, _ v: Int) -> UInt16 {
        UInt16((u & 31) | ((u >> 5) | (v & 15) << 1) << 5 | ((v >> 4) | 16) << 10)
    }

    @Test func aTexturedTrianglesTexcoordsStepAsItsColoursDo() throws {
        try drawingArea()
        let texture = (0..<64).flatMap { v in (0..<64).map { u in Self.texcoordTexel(u, v) } }
        try upload(x: 512, y: 0, width: 64, height: 64, texture)
        let page: UInt32 = 8 | 2 << 7
        // GP0(25h), raw: (10, 140) at (3, 5), (90, 150) at (60, 9), (30, 230) at (17, 58).
        let corners = [(x: 10, y: 140, u: 3, v: 5), (x: 90, y: 150, u: 60, v: 9), (x: 30, y: 230, u: 17, v: 58)]
        try gp0(0x2580_8080, Self.xy(10, 140), Self.uv(3, 5), Self.xy(90, 150), Self.uv(60, 9, page), Self.xy(30, 230), Self.uv(17, 58))
        // SwanStation's texels (2026-11-30), where 8a's rounding chose another.
        #expect(pixel(20, 150) == 0x42CA)
        #expect(pixel(60, 155) == 0x4367)
        #expect(pixel(25, 180) == 0x470E)
        for (x, y) in [(20, 150), (40, 160), (60, 155), (30, 200), (25, 180), (15, 145), (50, 170)] {
            let u = Self.planeValue(corners.map { ($0.x, $0.y, $0.u) }, x, y)
            let v = Self.planeValue(corners.map { ($0.x, $0.y, $0.v) }, x, y)
            #expect(pixel(x, y) == Self.texcoordTexel(u, v), "(\(x), \(y))")
        }
    }

    @Test func aSemiTransparentPixelIsDitheredTo15BitsThenBlendedThere() throws {
        try drawingArea()
        // B − F, undithered: over 80h (16), a front of 45h 87h C3h is 8, 16 and 24 in 5 bits, so 8, 0 and
        // 0. Blended over 8 bits and then cut, red would be 80h − 45h = 3Bh, 7.
        try gp0(0xE100_0000 | 2 << 5)
        try fill(x: 320, y: 0, width: 32, height: 16, Self.rgb(0x80, 0x80, 0x80))
        try gp0(0x6200_0000 | Self.rgb(0x45, 0x87, 0xC3), Self.xy(320, 0), 8 << 16 | 8)
        #expect(row(x: 320, y: 0, width: 4) == [0x0008, 0x0008, 0x0008, 0x0008])
        // B/2 + F/2, dithered: over 10h 30h 50h, a shaded quad of 41h 86h C5h is dithered to 5 bits first,
        // then blended (SwanStation's pixels, 2026-11-30).
        try gp0(0xE100_0000 | 1 << 9)
        try fill(x: 320, y: 16, width: 32, height: 16, Self.rgb(0x10, 0x30, 0x50))
        let color = Self.rgb(0x41, 0x86, 0xC5)
        try gp0(0x3A00_0000 | color, Self.xy(320, 16), color, Self.xy(328, 16), color, Self.xy(320, 24), color, Self.xy(328, 24))
        #expect(row(x: 320, y: 16, width: 4) == [0x4564, 0x4565, 0x4564, 0x4565])
        #expect(row(x: 320, y: 17, width: 4) == [0x4565, 0x4564, 0x4565, 0x4565])
        #expect(row(x: 320, y: 18, width: 4) == [0x4564, 0x4565, 0x4564, 0x4565])
        #expect(row(x: 320, y: 19, width: 4) == [0x4565, 0x4565, 0x4565, 0x4564])
    }

    /// A line's pixels as iStation reads them from SwanStation's recorded VRAM (8d, 2026-11-30; psx-spx
    /// gives no line algorithm): drawn from its left end — its second vertex where both share X — the minor
    /// coordinate in 16 fraction bits. Across a line wider than tall (or as wide), Y steps by its slope
    /// rounded away from zero, from a half (less one going up), so a tie rounds away from the start; down
    /// a taller one, X steps by its slope rounded down, from a half less one, so a tie rounds left. Each
    /// colour channel steps in 12 fraction bits from the start's, its step rounded toward zero, from a half.
    static func linePixels(
        from start: (x: Int, y: Int, color: [Int]), to end: (x: Int, y: Int, color: [Int])
    ) -> [(x: Int, y: Int, color: [Int])] {
        var (a, b) = (start, end)
        let length = max(abs(b.x - a.x), abs(b.y - a.y))
        if length == 0 { return [a] }
        if b.x <= a.x { swap(&a, &b) }
        let wide = b.x - a.x >= abs(b.y - a.y)
        func awayDivision(_ value: Int) -> Int { value >= 0 ? (value + length - 1) / length : -((-value + length - 1) / length) }
        let minorStep = wide ? awayDivision((b.y - a.y) << 16) : ((b.x - a.x) << 16) / length
        var minor = wide ? a.y << 16 + 1 << 15 - (b.y < a.y ? 1 : 0) : a.x << 16 + 1 << 15 - 1
        let colorSteps = (0..<3).map { ((b.color[$0] - a.color[$0]) << 12) / length }
        var colors = (0..<3).map { a.color[$0] << 12 + 1 << 11 }
        var pixels: [(x: Int, y: Int, color: [Int])] = []
        for step in 0...length {
            let color = colors.map { min(max($0 >> 12, 0), 255) }
            pixels.append(wide ? (a.x + step, minor >> 16, color) : (minor >> 16, a.y + (b.y > a.y ? step : -step), color))
            minor += minorStep
            for channel in 0..<3 { colors[channel] += colorSteps[channel] }
        }
        return pixels
    }

    @Test func aLineStepsAsSwanStationsDo() throws {
        try drawingArea()
        // Four flat lines where 8a's Bresenham steps the minor axis at another pixel.
        try gp0(0x4000_0000 | Self.white, Self.xy(185, 187), Self.xy(211, 200)) // wide, a tie rounded down
        try gp0(0x4000_0000 | Self.white, Self.xy(34, 47), Self.xy(69, 5)) // tall, a tie rounded left
        try gp0(0x4000_0000 | Self.white, Self.xy(269, 136), Self.xy(245, 149)) // wide, from (245, 149)
        try gp0(0x4000_0000 | Self.white, Self.xy(257, 99), Self.xy(273, 94)) // wide, going up
        // SwanStation's pixels (2026-11-30).
        #expect(pixel(186, 188) == Self.white15)
        #expect(pixel(186, 187) == 0)
        #expect(pixel(36, 44) == Self.white15)
        #expect(pixel(37, 44) == 0)
        #expect(pixel(257, 142) == Self.white15)
        #expect(pixel(257, 143) == 0)
        #expect(pixel(265, 96) == Self.white15)
        #expect(pixel(265, 97) == 0)
        for (start, end) in [((185, 187), (211, 200)), ((34, 47), (69, 5)), ((269, 136), (245, 149)), ((257, 99), (273, 94))] {
            let pixels = Self.linePixels(from: (start.0, start.1, [255, 255, 255]), to: (end.0, end.1, [255, 255, 255]))
            for pixel in pixels { #expect(self.pixel(pixel.x, pixel.y) == Self.white15, "(\(pixel.x), \(pixel.y))") }
        }
        // Shaded lines: one tall, drawn from its second vertex, its left; and one straight down, drawn up
        // from its second vertex, which shares its X (SwanStation's pixels, 2026-11-30).
        let lines = [
            ((x: 19, y: 74 + 100, color: [60, 253, 230]), (x: 10, y: 34 + 100, color: [241, 194, 107])),
            ((x: 14, y: 205, color: [0, 255, 37]), (x: 14, y: 215, color: [255, 0, 250])),
        ]
        for (first, second) in lines {
            try gp0(
                0x5000_0000 | Self.rgb(first.color[0], first.color[1], first.color[2]), Self.xy(first.x, first.y),
                Self.rgb(second.color[0], second.color[1], second.color[2]), Self.xy(second.x, second.y)
            )
        }
        #expect(pixel(10, 136) == 0x3B1D)
        #expect(pixel(11, 138) == 0x3B3B)
        #expect(pixel(13, 146) == 0x4B57)
        #expect(pixel(16, 159) == 0x5F90)
        #expect(pixel(14, 210) == 0x4A10)
        for (first, second) in lines {
            for line in Self.linePixels(from: first, to: second) {
                #expect(pixel(line.x, line.y) == Self.bgr15(line.color[0], line.color[1], line.color[2]), "(\(line.x), \(line.y))")
            }
        }
    }

    @Test func rectanglesCome1And8And16SquareOrOfAVariableSize() throws {
        try drawingArea()
        try gp0(0x6800_0000 | Self.white, Self.xy(0, 400)) // GP0(68h): 1 × 1
        try gp0(0x7000_0000 | Self.white, Self.xy(10, 400)) // GP0(70h): 8 × 8
        try gp0(0x7800_0000 | Self.white, Self.xy(30, 400)) // GP0(78h): 16 × 16
        try gp0(0x6000_0000 | Self.white, Self.xy(60, 400), 3 << 16 | 5) // GP0(60h): 5 × 3
        for y in 398..<420 {
            for x in 0..<70 {
                let inside = (x == 0 && y == 400)
                    || ((10..<18).contains(x) && (400..<408).contains(y))
                    || ((30..<46).contains(x) && (400..<416).contains(y))
                    || ((60..<65).contains(x) && (400..<403).contains(y))
                #expect(pixel(x, y) == (inside ? Self.white15 : 0), "(\(x), \(y))")
            }
        }
    }
}
