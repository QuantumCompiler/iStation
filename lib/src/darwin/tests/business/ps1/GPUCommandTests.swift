// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

@testable import BusinessPS1
import BusinessR3000A
import Testing

/// GP0's commands that don't rasterize, and GP1's that 8a adds (psx-spx, "GPU Memory Transfer
/// Commands", "GPU Rendering Attribute Commands", "GPU Display Control Commands", "GPU Status
/// Register"). Every word goes through the bus at 0x1F801810 and 0x1F801814, and VRAM is read back
/// through `GPU.withVRAM(_:)`; each expected pixel is worked out here from psx-spx's rules. The import
/// is `@testable` for GP1(06h)'s range and GP1(08h)'s raw widths, which only the timers and GPUSTAT read.
@Suite struct GPUCommandTests {
    let bus = makeMachine().bus

    func gp0(_ words: UInt32...) throws { try gp0(words) }

    func gp0(_ words: [UInt32]) throws {
        for word in words { try bus.store32(0x1F80_1810, word) }
    }

    func gp1(_ word: UInt32) throws { try bus.store32(0x1F80_1814, word) }

    func gpuread() throws -> UInt32 { try bus.load32(0x1F80_1810) }

    func gpustat() throws -> UInt32 { try bus.load32(0x1F80_1814) }

    func pixel(_ x: Int, _ y: Int) -> UInt16 { bus.gpu.withVRAM { $0[y * 1024 + x] } }

    func row(x: Int, y: Int, width: Int) -> [UInt16] { (x..<x + width).map { pixel($0, y) } }

    /// GP0(A0h) and its pixels, two to a word; an odd last word is padded with FFFFh, which must
    /// never reach VRAM.
    func upload(x: UInt32, y: UInt32, width: UInt32, height: UInt32, _ pixels: [UInt16]) throws {
        try gp0(0xA000_0000, y << 16 | x, height << 16 | width)
        var index = 0
        while index < pixels.count {
            let high = index + 1 < pixels.count ? pixels[index + 1] : 0xFFFF
            try gp0(UInt32(high) << 16 | UInt32(pixels[index]))
            index += 2
        }
    }

    /// A fill of (0, 0) to (15, 0) whose colour is `marker` in 15 bits: it lands only if the words
    /// before it were consumed exactly.
    func fillMarker(_ marker: UInt16) throws {
        let red = UInt32(marker & 0x1F) << 3, green = UInt32((marker >> 5) & 0x1F) << 3
        try gp0(0x0200_0000 | green << 8 | red, 0, 1 << 16 | 16)
    }

    // MARK: - GP0(02h): the fill

    @Test func theFillAlignsXDownAndRoundsTheWidthUpToSixteen() throws {
        // psx-spx: Xpos AND 3F0h, Xsiz ((Xsiz AND 3FFh)+0Fh) AND NOT 0Fh, Ypos AND 1FFh, Ysiz AND 1FFh.
        // X 19 becomes 16 and width 17 becomes 32.
        try gp0(0x020F_84F8, 5 << 16 | 19, 3 << 16 | 17)
        // psx-spx: each channel's top 5 bits (F8h, 84h, 0Fh: 31, 16, 1), the mask bit 0.
        let colour: UInt16 = 0x061F
        for y in 5...7 { #expect(row(x: 16, y: y, width: 32) == Array(repeating: colour, count: 32)) }
        #expect(pixel(15, 5) == 0)
        #expect(pixel(48, 5) == 0)
        #expect(pixel(16, 4) == 0)
        #expect(pixel(16, 8) == 0)
    }

    @Test func theFillWrapsAtVRAMsEdgesAndIgnoresTheMaskSettings() throws {
        try upload(x: 4, y: 0, width: 1, height: 1, [0x8001]) // a masked pixel
        try gp0(0xE600_0003) // set and check the mask bit: psx-spx's fill does neither
        try gp0(0x0200_00F8, 511 << 16 | 0x3F0, 2 << 16 | 32) // 32 × 2 from (1008, 511)
        #expect(row(x: 1008, y: 511, width: 16) == Array(repeating: 0x001F, count: 16))
        #expect(row(x: 0, y: 511, width: 16) == Array(repeating: 0x001F, count: 16))
        #expect(row(x: 0, y: 0, width: 16) == Array(repeating: 0x001F, count: 16))
        #expect(pixel(1007, 511) == 0)
        #expect(pixel(16, 0) == 0)
        #expect(pixel(0, 1) == 0)
    }

    @Test func aFillOfNoWidthOrOf512RowsDrawsNothing() throws {
        // psx-spx: no fill at Xsiz or Ysiz 0, and a full 512 rows masks to 0.
        try gp0(0x02FF_FFFF, 0, 4 << 16 | 0)
        try gp0(0x02FF_FFFF, 0, 512 << 16 | 16)
        #expect(bus.gpu.withVRAM { $0.allSatisfy { $0 == 0 } })
    }

    // MARK: - GP0(80h): VRAM to VRAM

    @Test func aCopyMovesARectangleAndWrapsAtVRAMsEdges() throws {
        try upload(x: 100, y: 100, width: 2, height: 2, [1, 2, 3, 4])
        try gp0(0x8000_0000, 100 << 16 | 100, 511 << 16 | 1023, 2 << 16 | 2)
        #expect(pixel(1023, 511) == 1)
        #expect(pixel(0, 511) == 2)
        #expect(pixel(1023, 0) == 3)
        #expect(pixel(0, 0) == 4)
        #expect(row(x: 100, y: 100, width: 2) == [1, 2]) // the source stays
    }

    @Test func anOverlappingCopyRunsRowByRowLeftToRight() throws {
        // psx-spx doesn't say what an overlapping copy does; ProjectPSX copies pixel by pixel, top row
        // first, left to right, so a copy one pixel right repeats the first pixel along the row...
        try upload(x: 0, y: 10, width: 4, height: 1, [1, 2, 3, 4])
        try gp0(0x8000_0000, 10 << 16 | 0, 10 << 16 | 1, 1 << 16 | 4)
        #expect(row(x: 0, y: 10, width: 5) == [1, 1, 1, 1, 1])
        // ...and one pixel left moves the row cleanly.
        try upload(x: 0, y: 20, width: 4, height: 1, [1, 2, 3, 4])
        try gp0(0x8000_0000, 20 << 16 | 1, 20 << 16 | 0, 1 << 16 | 3)
        #expect(row(x: 0, y: 20, width: 4) == [2, 3, 4, 4])
        // A copy one row down repeats the first row, as each row reads what the last one wrote.
        try upload(x: 0, y: 30, width: 2, height: 1, [5, 6])
        try gp0(0x8000_0000, 30 << 16 | 0, 31 << 16 | 0, 3 << 16 | 2)
        #expect(row(x: 0, y: 33, width: 2) == [5, 6])
    }

    @Test func aCopySetsAndChecksTheMaskBit() throws {
        try upload(x: 0, y: 0, width: 2, height: 1, [0x0001, 0x0002])
        try upload(x: 10, y: 0, width: 2, height: 1, [0x8007, 0x0000])
        try gp0(0xE600_0003) // set and check (psx-spx: the copy honours both, halfword by halfword)
        try gp0(0x8000_0000, 0, 10, 1 << 16 | 2)
        #expect(pixel(10, 0) == 0x8007) // masked: kept
        #expect(pixel(11, 0) == 0x8002) // copied, its mask bit set
    }

    // MARK: - GP0(A0h) and GP0(C0h): CPU to VRAM and back

    @Test func anUploadReadsBackThroughGPUREAD() throws {
        try upload(x: 64, y: 32, width: 3, height: 2, [1, 2, 3, 4, 5, 6])
        #expect(row(x: 64, y: 32, width: 3) == [1, 2, 3])
        #expect(row(x: 64, y: 33, width: 3) == [4, 5, 6])
        #expect(try gpustat() & 0x1800_0000 == 0x1000_0000) // ready for a DMA block, nothing to send

        try gp1(0x0400_0003) // DMA direction: GPUREAD to the CPU
        try gp0(0xC000_0000, 32 << 16 | 64, 2 << 16 | 3)
        // Bit 27 ready to send, bit 25 its DMA request, bit 28 clear while VRAM is sent.
        #expect(try gpustat() & 0x1A00_0000 == 0x0A00_0000)
        #expect(try gpuread() == 0x0002_0001)
        #expect(try gpuread() == 0x0004_0003)
        #expect(try gpustat() & 0x0800_0000 != 0)
        #expect(try gpuread() == 0x0006_0005)
        #expect(try gpustat() & 0x1A00_0000 == 0x1000_0000) // done
        #expect(try gpuread() == 0) // the latch again, which nothing has filled
    }

    @Test func anOddSizedTransferDropsItsPaddingAndEndsAfterItsLastWord() throws {
        // psx-spx: an odd count of halfwords is padded to a whole word.
        try upload(x: 0, y: 0, width: 3, height: 1, [7, 8, 9])
        #expect(row(x: 0, y: 0, width: 4) == [7, 8, 9, 0])
        try gp0(0xC000_0000, 0, 1 << 16 | 3)
        #expect(try gpuread() == 0x0008_0007)
        #expect(try gpuread() & 0xFFFF == 9)
        // ProjectPSX counts the halfwords down by two past 0, so its download never ends.
        #expect(try gpustat() & 0x1800_0000 == 0x1000_0000)
    }

    @Test func anUploadWrapsAtVRAMsEdges() throws {
        try upload(x: 1023, y: 511, width: 2, height: 2, [1, 2, 3, 4])
        #expect(pixel(1023, 511) == 1)
        #expect(pixel(0, 511) == 2)
        #expect(pixel(1023, 0) == 3)
        #expect(pixel(0, 0) == 4)
    }

    @Test func aTransferSizeOf0MeansTheWholeAxis() throws {
        // psx-spx: ((size - 1) AND 3FFh) + 1, so 0 is 1024 wide.
        try upload(x: 0, y: 3, width: 0, height: 1, (0..<1024).map { UInt16($0) })
        #expect(pixel(1023, 3) == 1023)
        try fillMarker(0x0123) // GP0 is back to commands after the 512th word
        #expect(pixel(0, 0) == 0x0123)
    }

    @Test func e6SetsTheMaskBitOnAnUpload() throws {
        try gp0(0xE600_0001)
        try upload(x: 10, y: 10, width: 2, height: 1, [0x0001, 0x7FFF])
        #expect(row(x: 10, y: 10, width: 2) == [0x8001, 0xFFFF])
    }

    @Test func anUploadSkipsMaskedPixelsWhenE6ChecksThem() throws {
        try upload(x: 10, y: 10, width: 2, height: 1, [0x8001, 0x0002])
        try gp0(0xE600_0002)
        try upload(x: 10, y: 10, width: 2, height: 1, [0x1111, 0x2222])
        #expect(row(x: 10, y: 10, width: 2) == [0x8001, 0x2222])
    }

    @Test func dmaUploadsAndDownloadsVRAMWordByWord() throws {
        let words: [UInt32] = [0xA000_0000, 40 << 16 | 20, 2 << 16 | 4, 0x0002_0001, 0x0004_0003, 0x0006_0005, 0x0008_0007]
        for (index, word) in words.enumerated() { try bus.store32(0x8000_1000 + UInt32(index * 4), word) }
        try bus.store32(0x1F80_10F0, 0x0765_4321 | 0x0000_0800) // DPCR: the GPU's channel on
        try bus.store32(0x1F80_10A0, 0x0000_1000)
        try bus.store32(0x1F80_10A4, 0x0001_0007) // one block of seven words
        try bus.store32(0x1F80_10A8, 0x0100_0201) // from RAM, sync mode 1, start
        #expect(row(x: 20, y: 40, width: 4) == [1, 2, 3, 4])
        #expect(row(x: 20, y: 41, width: 4) == [5, 6, 7, 8])

        try gp1(0x0400_0003)
        try gp0(0xC000_0000, 40 << 16 | 20, 2 << 16 | 4)
        try bus.store32(0x1F80_10A0, 0x0000_2000)
        try bus.store32(0x1F80_10A4, 0x0001_0004)
        try bus.store32(0x1F80_10A8, 0x0100_0200) // to RAM, sync mode 1, start
        for index in 0..<4 { #expect(try bus.load32(0x8000_2000 + UInt32(index * 4)) == words[3 + index]) }
        #expect(try gpustat() & 0x0A00_0000 == 0) // sent, and no request left
    }

    // MARK: - GP0(E1h)–(E6h) and GPUSTAT

    @Test func gpustatsBits0To12FollowE1AndE6() throws {
        try gp0(0xE100_37FF) // every draw mode bit, the rectangle flips (12, 13) too
        // Bits 0–10 are E1h's; its bit 11 is GPUSTAT's 15, and only once GP1(09h) allows it.
        #expect(try gpustat() & 0x9FFF == 0x07FF)
        try gp0(0xE600_0003)
        #expect(try gpustat() & 0x1FFF == 0x1FFF)
        try gp0(0xE600_0002)
        #expect(try gpustat() & 0x1800 == 0x1000)
        try gp1(0x0900_0001) // GP1(09h): the texture disable allowed
        try gp0(0xE100_0800)
        #expect(try gpustat() & 0x87FF == 0x8000)
        try gp1(0) // GP1(00h) resets E1h–E6h; psx-spx: it leaves GP1(09h)
        #expect(try gpustat() & 0x7FFF_FFFF == 0x1480_2000)
        try gp0(0xE100_0800)
        #expect(try gpustat() & 0x8000 != 0)
    }

    @Test func aTexturedPolygonsTexturePageSetsTheDrawMode() throws {
        try gp0(0xE100_0600) // dithering and drawing to the display
        // GP0(2Ch), a textured quad: its second vertex's texcoord word carries the page, 09FFh. psx-spx:
        // the page sets bits 0–8 and 11 and leaves 9 and 10, where ProjectPSX's would clear them. It leaves
        // 12 and 13 too, which GPUSTAT doesn't show: `GPURasterizerTests` draws their flips after a page.
        try gp0(0x2C00_0000, 0, 0, 0, 0x09FF_0000, 0, 0, 0, 0)
        #expect(try gpustat() & 0x07FF == 0x07FF)
        // GP0(34h), a shaded textured triangle: the page is its sixth word.
        try gp0(0x3400_0000, 0, 0, 0, 0, 0x0012_0000, 0, 0, 0)
        #expect(try gpustat() & 0x07FF == 0x0612)
        try gp0(0x2000_0000, 0, 0, 0) // untextured: the mode stays
        #expect(try gpustat() & 0x07FF == 0x0612)
    }

    // MARK: - Draw commands' lengths

    /// A draw command's words, worked out from psx-spx's bit layout ("GPU Render Polygon Commands",
    /// "Line Commands", "Rectangle Commands"), not from the GPU's table.
    static func length(of opcode: UInt32) -> Int {
        switch opcode >> 5 {
        case 1:
            let vertices = opcode & 0x08 != 0 ? 4 : 3
            let perVertex = 1 + (opcode & 0x04 != 0 ? 1 : 0) + (opcode & 0x10 != 0 ? 1 : 0)
            return vertices * perVertex + (opcode & 0x10 != 0 ? 0 : 1)
        case 2:
            return opcode & 0x10 != 0 ? 4 : 3
        default:
            return 2 + (opcode & 0x04 != 0 ? 1 : 0) + ((opcode >> 3) & 0x3 == 0 ? 1 : 0)
        }
    }

    @Test func everyDrawCommandConsumesItsWords() throws {
        // A0000000h, the filler, would start an upload if it were read as a command, and swallow the
        // fill after it; a command that took a word too many would swallow the fill's first.
        for opcode: UInt32 in 0x20...0x7F where opcode & 0xE8 != 0x48 { // polylines have their own test
            try gp1(0x0100_0000)
            try gp0([opcode << 24] + Array(repeating: 0xA000_0000, count: Self.length(of: opcode) - 1))
            try fillMarker(UInt16(opcode))
            #expect(pixel(0, 0) == UInt16(opcode), "GP0(\(String(opcode, radix: 16))h)")
        }
    }

    @Test func aPolylineRunsToItsTerminatorPastSixteenWords() throws {
        // Forty vertices, where ProjectPSX's direct path holds sixteen words.
        try gp0([0x4800_0000] + Array(repeating: 0xA000_0000, count: 40) + [0x5555_5555])
        try fillMarker(0x0048)
        #expect(pixel(0, 0) == 0x0048)
        // psx-spx: any word whose bits 12–15 and 28–31 are 5 ends it, 50005000h as well.
        try gp0(0x4A00_0000, 0xA000_0000, 0xA000_0000, 0xA000_0000, 0x5000_5000)
        try fillMarker(0x004A)
        #expect(pixel(0, 0) == 0x004A)
    }

    @Test func aShadedPolylinesTerminatorComesInPlaceOfAColour() throws {
        // psx-spx: "the terminator value occurs on the first word of the vertex", its colour, so a
        // vertex shaped like it is a vertex.
        try gp0(0x5800_0000, 0xA000_0000, 0x0000_00FF, 0xA000_0000) // c0, v0, c1, v1
        try gp0(0x0000_FF00, 0x5000_5000) // c2, v2
        try gp0(0x5555_5555)
        try fillMarker(0x0058)
        #expect(pixel(0, 0) == 0x0058)
    }

    @Test func aPolylinesFirstSegmentTakesTerminatorShapedWordsAsVertices() throws {
        // The first segment's two vertices always come, as ProjectPSX's line reads them; a terminator
        // is looked for from the third vertex on.
        try gp0(0x4800_0000, 0x5555_5555, 0x5555_5555, 0x5555_5555)
        try fillMarker(0x0049)
        #expect(pixel(0, 0) == 0x0049)
    }

    // MARK: - The rest of GP0

    @Test func gp0_1FhRequestsTheInterruptAndGP1_02hAcknowledgesIt() throws {
        try gp0(0x1F00_0000)
        #expect(try gpustat() & 0x0100_0000 != 0)
        try gp1(0x0200_0000)
        #expect(try gpustat() & 0x0100_0000 == 0)
    }

    @Test func theNoOpCommandsTakeAWordEach() throws {
        for opcode: UInt32 in [0x00, 0x01, 0x03, 0x1E, 0xE0, 0xE7, 0xEF, 0xF0, 0xFF] { try gp0(opcode << 24 | 0xA0_0000) }
        try fillMarker(0x0101)
        #expect(pixel(0, 0) == 0x0101)
    }

    // MARK: - GP1

    @Test func gp1_10hLatchesTheGPUsSettingsIntoGPUREAD() throws {
        try gp0(0xE2FF_FFFF, 0xE300_0000 | 0xAA << 10 | 0x155, 0xE400_0000 | 0x1F0 << 10 | 0x2AB)
        try gp0(0xE500_0000 | 0x7FE << 11 | 0x7FF) // offsets −1 and −2
        try gp1(0x1000_0002)
        #expect(try gpuread() == 0x000F_FFFF) // psx-spx: 20 bits
        try gp1(0x1000_0003)
        #expect(try gpuread() == 0xAA << 10 | 0x155)
        try gp1(0x1000_0004)
        #expect(try gpuread() == 0x1F0 << 10 | 0x2AB)
        try gp1(0x1000_0005)
        #expect(try gpuread() == 0x7FE << 11 | 0x7FF) // psx-spx: 22 bits
        try gp1(0x1000_0007)
        #expect(try gpuread() == 2) // the v2 GPU
        try gp1(0x1000_0008)
        #expect(try gpuread() == 0)
        try gp1(0x1000_0012) // psx-spx: 10h–FFFFFFh mirror 00h–0Fh
        #expect(try gpuread() == 0x000F_FFFF)
        for nothing: UInt32 in [0x0, 0x1, 0x6, 0x9, 0xF] { // psx-spx: these leave the latch
            try gp1(0x1000_0000 | nothing)
            #expect(try gpuread() == 0x000F_FFFF)
        }
        try gp1(0x1F00_0003) // GP1(1Fh) is GP1(10h)
        #expect(try gpuread() == 0xAA << 10 | 0x155)
        try gp1(0x5000_0004) // and GP1(50h), its mirror
        #expect(try gpuread() == 0x1F0 << 10 | 0x2AB)
    }

    @Test func gp1_01hEndsAnUploadAndACommandHalfSent() throws {
        try gp0(0xA000_0000, 0, 1 << 16 | 4) // 4 × 1: two words, one sent
        try gp0(0x0002_0001)
        try gp1(0x0100_0000)
        try gp0(0x0200_00F8, 8 << 16) // a fill's first two words
        try gp1(0x0100_0000)
        try gp0(0x0200_00F8, 2 << 16, 1 << 16 | 16) // a whole fill, decoded from its first word
        #expect(row(x: 0, y: 0, width: 4) == [1, 2, 0, 0])
        #expect(pixel(0, 2) == 0x001F)
        #expect(pixel(0, 8) == 0)
    }

    @Test func gp1_05hTo08hSetTheDisplaysState() throws {
        let gpu = bus.gpu
        // GP1(05h): psx-spx's X in bits 0–9 and Y in 10–18, odd ones included (ProjectPSX drops bit 0
        // of both); bits 19–23 unused.
        try gp1(0x0500_0000 | 0xF8_0000 | 0x0F1 << 10 | 0x123)
        #expect(gpu.displayStartX == 0x123)
        #expect(gpu.displayStartY == 0x0F1)
        try gp1(0x0600_0000 | 0xA00 << 12 | 0x260)
        #expect(gpu.displayX1 == 0x260)
        #expect(gpu.displayX2 == 0xA00)
        try gp1(0x0700_0000 | 0x0F0 << 10 | 0x020)
        #expect(gpu.displayY1 == 0x020)
        #expect(gpu.displayY2 == 0x0F0)
        try gp1(0x0800_0037) // 640 wide, 480 lines, 24 bits, interlaced
        #expect(gpu.horizontalResolution1 == 3)
        #expect(gpu.horizontalResolution2 == 0)
        #expect(gpu.horizontalResolution == 640)
        #expect(gpu.verticalResolution == 480)
        #expect(gpu.is24Bit)
        let widths: [(mode: UInt32, width: Int)] = [(0x00, 256), (0x01, 320), (0x02, 512), (0x40, 368), (0x43, 368)]
        for (mode, width) in widths {
            try gp1(0x0800_0000 | mode)
            #expect(gpu.horizontalResolution == width)
        }
        #expect(gpu.verticalResolution == 240)
        #expect(!gpu.is24Bit)
        try gp1(0x0300_0000)
        #expect(!gpu.displayDisabled)
        try gp1(0)
        #expect(gpu.displayStartX == 0)
        #expect(gpu.displayStartY == 0)
        #expect(gpu.displayDisabled)
        #expect(gpu.displayX1 == 0x200)
        #expect(gpu.displayY2 == 0x0FF) // SwanStation's blank at line 255 (8d); psx-spx's 010h + 240
    }

    @Test func gp1_08hsBit2Means480LinesOnlyWithInterlace() throws {
        // psx-spx: GP1(08h)'s bit 2 is 480 lines "when Bit5=1", vertical interlace; otherwise 240. GPUSTAT's
        // bit 19 shows bit 2 as written, either way.
        let modes: [(mode: UInt32, lines: Int)] = [(0x00, 240), (0x04, 240), (0x20, 240), (0x24, 480)]
        for (mode, lines) in modes {
            try gp1(0x0800_0000 | mode)
            #expect(bus.gpu.verticalResolution == lines, "GP1(08h) mode \(String(mode, radix: 16))h")
            #expect(try gpustat() >> 19 & 1 == mode >> 2 & 1, "GP1(08h) mode \(String(mode, radix: 16))h")
        }
    }
}
