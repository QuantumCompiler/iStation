// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2019 Pedro Cortés
// SPDX-FileCopyrightText: 2026 iStation contributors
// Ported from BluestormDNA/ProjectPSX/ProjectPSX/Devices/GPU/GPU.cs — Copyright (c) 2019 Pedro Cortés

/// GP0: its command buffer, decoded a word at a time, the dispatch, the VRAM transfers and the
/// rendering attributes E1h–E6h. Draw commands are gathered here and handed to the rasterizer
/// (`GPURasterizer.swift`).
///
/// Where it departs from ProjectPSX (psx-spx decides):
/// - One 16-bit VRAM, so the fill writes 15-bit colour and the transfers move halfwords as they are
///   (the decision of 2026-11-29); ProjectPSX's fill keeps 8 bits a channel in its 32-bit copy.
/// - Only the direct path is ported (`:338–355`): DMA hands GP0 a word at a time (the decision of
///   2026-11-29). ProjectPSX's span path for DMA (`:357–371`) isn't.
/// - A polyline streams: each vertex after the first segment draws as it comes, and the polyline ends at
///   its terminator however long it is. ProjectPSX's direct path gathers it into its 16-word buffer,
///   so a longer one is cut at 16 words.
/// - Every transfer's coordinates wrap to VRAM, its upload's mask check included; ProjectPSX reads
///   that check's pixel unwrapped.
extension GPU {
    /// Each GP0 command's length in words, by opcode: ProjectPSX's table (`:1247–1265`), read on a
    /// command's first word, with two changes:
    /// - A rectangle's length follows its bits, as psx-spx's "Rectangle Commands" lay them out: the size
    ///   in bits 3–4 (a word more when variable) and a word more when textured (bit 2). ProjectPSX gives
    ///   63h, 69h, 6Bh, 71h, 73h and 79h one word, where their neighbours take three or two.
    /// - A polyline's (48h–4Fh, 58h–5Fh) is its first segment's, three or four words, where ProjectPSX's
    ///   is its 16-word buffer; the rest stream (`continuePolyline(_:)`).
    static let commandSizes: [UInt8] = [
        // 0  1  2  3  4  5  6  7  8  9  A  B  C  D  E  F
        1, 1, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, // 0
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, // 1
        4, 4, 4, 4, 7, 7, 7, 7, 5, 5, 5, 5, 9, 9, 9, 9, // 2
        6, 6, 6, 6, 9, 9, 9, 9, 8, 8, 8, 8, 12, 12, 12, 12, // 3
        3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, // 4
        4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, // 5
        3, 3, 3, 3, 4, 4, 4, 4, 2, 2, 2, 2, 3, 3, 3, 3, // 6
        2, 2, 2, 2, 3, 3, 3, 3, 2, 2, 2, 2, 3, 3, 3, 3, // 7
        4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, // 8
        4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, // 9
        3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, // A
        3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, // B
        3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, // C
        3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, // D
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, // E
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, // F
    ]

    // MARK: - Words

    /// A word for GP0 (0x1F801810), from a store or from DMA, one at a time: a command's, an upload's
    /// pixels or a polyline's next vertex.
    func writeGP0(_ value: UInt32) {
        switch gp0Mode {
        case .command: decode(value)
        case .upload: upload(value)
        case .polyline: continuePolyline(value)
        }
    }

    /// ProjectPSX's direct path (`:338–355`): the first word names the command and its length, and the
    /// command runs once all its words have come. The buffer never holds more than the table's longest.
    @inline(__always)
    func decode(_ value: UInt32) {
        if commandCount == 0 {
            command = value >> 24
            commandSize = Int(Self.commandSizes[Int(command)])
        }
        commandBuffer[commandCount] = value
        commandCount &+= 1
        guard commandCount == commandSize else { return }
        commandCount = 0
        execute()
    }

    /// ProjectPSX's `ExecuteGP0` (`:373–406`), over the gathered words.
    func execute() {
        switch command {
        // NOP, and the texture cache cleared, which isn't modelled (ProjectPSX's).
        case 0x00, 0x01: break
        case 0x02: fillRectangle()
        // A known divergence: psx-spx says GP0(1Fh) requests IRQ1, where here, as in ProjectPSX
        // (`:442–445`), only GPUSTAT's bit 24 is set and no interrupt is raised. Kept by the decision of
        // 2026-11-29 (everything else as ProjectPSX does it) until 8b's comparison with SwanStation
        // needs it.
        case 0x1F: interruptRequested = true
        case 0x20...0x3F: gatherPolygon()
        case 0x40...0x5F: gatherLine()
        case 0x60...0x7F: drawRectangle(commandBuffer)
        case 0x80...0x9F: copyRectangle()
        case 0xA0...0xBF: beginUpload()
        case 0xC0...0xDF: beginDownload()
        case 0xE1: setDrawMode(commandBuffer[0])
        case 0xE2: setTextureWindow(commandBuffer[0])
        case 0xE3: setDrawingAreaTopLeft(commandBuffer[0])
        case 0xE4: setDrawingAreaBottomRight(commandBuffer[0])
        case 0xE5: setDrawingOffset(commandBuffer[0])
        case 0xE6: setMaskBit(commandBuffer[0])
        // 03h–1Eh, E0h and E7h–FFh do nothing (psx-spx); ProjectPSX logs F0h–FFh.
        default: break
        }
    }

    // MARK: - Draw commands

    /// GP0(20h–3Fh): a textured polygon's page applied, as ProjectPSX applies it while reading the
    /// second vertex (`:493–503`), then the polygon handed to the rasterizer.
    func gatherPolygon() {
        let first = commandBuffer[0]
        if first & (1 << 26) != 0 {
            // The page is in the second vertex's texcoord word's upper half: the fifth word, or the
            // sixth when shaded, its colour coming first.
            applyTexturePage((first & (1 << 28) != 0 ? commandBuffer[5] : commandBuffer[4]) >> 16)
        }
        drawPolygon(commandBuffer)
    }

    /// GP0(40h–5Fh): a line's segment handed to the rasterizer, as ProjectPSX reads it (`:633–660`);
    /// a polyline's first, its vertices after it streaming through `continuePolyline(_:)`.
    func gatherLine() {
        let first = commandBuffer[0], shaded = first & (1 << 28) != 0
        let startColor = first & 0xFF_FFFF
        let endColor = shaded ? commandBuffer[2] & 0xFF_FFFF : startColor
        let end = shaded ? commandBuffer[3] : commandBuffer[2]
        drawLine(command: first, from: commandBuffer[1], to: end, startColor: startColor, endColor: endColor)
        guard first & (1 << 27) != 0 else { return }
        polylineCommand = first
        polylineVertex = end
        polylineColor = endColor
        polylineAwaitsVertex = false
        gp0Mode = .polyline
    }

    /// A polyline's next word after its first segment. psx-spx: the list ends at a word whose bits
    /// 12–15 and 28–31 are 5 (`& 0xF000F000 == 0x50005000`), which comes in a vertex's first word, its
    /// colour on a shaded polyline; ProjectPSX's decode looks for it in every word, the first two
    /// vertices' and the command's own included, while its line (`:662`) looks where psx-spx does.
    /// However many vertices come, the polyline holds two, so it needs no more room.
    func continuePolyline(_ value: UInt32) {
        if polylineAwaitsVertex {
            drawLine(command: polylineCommand, from: polylineVertex, to: value, startColor: polylineColor, endColor: polylineNextColor)
            polylineVertex = value
            polylineColor = polylineNextColor
            polylineAwaitsVertex = false
            return
        }
        if value & 0xF000_F000 == 0x5000_5000 {
            gp0Mode = .command
            return
        }
        if polylineCommand & (1 << 28) != 0 {
            polylineNextColor = value & 0xFF_FFFF
            polylineAwaitsVertex = true
        } else {
            drawLine(command: polylineCommand, from: polylineVertex, to: value, startColor: polylineColor, endColor: polylineColor)
            polylineVertex = value
        }
    }

    // MARK: - GP0(02h): the fill

    /// GP0(02h), ProjectPSX's `:414–440` and psx-spx's rules, on which the two agree: X aligned down to
    /// 16 (`& 0x3F0`), the width rounded up to 16 (`((w & 0x3FF) + 0xF) & ~0xF`), Y and the height
    /// `& 0x1FF`, wrapping at VRAM's edges; none at a width or height of 0. psx-spx: the 24-bit colour
    /// loses each channel's low 3 bits and the mask bit is 0, whatever GP0(E6h) says, and the drawing
    /// area doesn't clip it.
    func fillRectangle() {
        let color = commandBuffer[0], position = commandBuffer[1], size = commandBuffer[2]
        let pixel = UInt16(truncatingIfNeeded: (color >> 3) & 0x001F | (color >> 6) & 0x03E0 | (color >> 9) & 0x7C00)
        let x = Int(position & 0x3F0), y = Int((position >> 16) & 0x1FF)
        let width = Int(((size & 0x3FF) + 0xF) & ~0xF), height = Int((size >> 16) & 0x1FF)
        for row in 0..<height {
            let line = vram.row(y + row)
            if x + width <= VRAM.width {
                (line + x).update(repeating: pixel, count: width)
            } else {
                for column in 0..<width { line[(x + column) & 0x3FF] = pixel }
            }
        }
    }

    // MARK: - GP0(80h–DFh): the transfers

    /// A transfer's size word as psx-spx gives it: `((n - 1) & 0x3FF) + 1` wide and
    /// `((n - 1) & 0x1FF) + 1` high, so 0 is the whole axis (ProjectPSX's `:880–881`).
    static func transferSize(_ word: UInt32) -> (width: Int, height: Int) {
        (Int(((word & 0xFFFF) &- 1) & 0x3FF) + 1, Int(((word >> 16) &- 1) & 0x1FF) + 1)
    }

    /// GP0(80h–9Fh), ProjectPSX's `:868–897`: halfword by halfword, top row first, left to right, each
    /// read from VRAM as the copy has left it, so an overlapping copy repeats what it has just written
    /// (psx-spx doesn't say what one does). The mask bit is set and checked as GP0(E6h) says (psx-spx).
    func copyRectangle() {
        let source = commandBuffer[1], destination = commandBuffer[2]
        let sourceX = Int(source & 0x3FF), sourceY = Int((source >> 16) & 0x1FF)
        let destinationX = Int(destination & 0x3FF), destinationY = Int((destination >> 16) & 0x1FF)
        let size = Self.transferSize(commandBuffer[3])
        for row in 0..<size.height {
            for column in 0..<size.width {
                let x = destinationX + column, y = destinationY + row
                if checksMaskBeforeDrawing && vram[x, y] & 0x8000 != 0 { continue }
                vram[x, y] = vram[sourceX + column, sourceY + row] | maskWhileDrawing
            }
        }
    }

    /// GP0(A0h–BFh), ProjectPSX's `:899–919`: the words after it are the rectangle's halfwords, two to
    /// a word, the low one first.
    func beginUpload() {
        let position = commandBuffer[1], size = Self.transferSize(commandBuffer[2])
        uploadX = Int(position & 0x3FF)
        uploadY = Int((position >> 16) & 0x1FF)
        uploadOriginX = uploadX
        uploadWidth = size.width
        uploadRemaining = size.width * size.height
        gp0Mode = .upload
    }

    /// An upload's word, ProjectPSX's `:280–300`: its two halfwords, and back to commands after the
    /// last. psx-spx: an odd count is padded to a whole word, whose spare halfword is dropped.
    @inline(__always)
    func upload(_ value: UInt32) {
        uploadPixel(UInt16(truncatingIfNeeded: value))
        uploadRemaining &-= 1
        guard uploadRemaining > 0 else {
            gp0Mode = .command
            return
        }
        uploadPixel(UInt16(truncatingIfNeeded: value >> 16))
        uploadRemaining &-= 1
        if uploadRemaining <= 0 { gp0Mode = .command }
    }

    /// ProjectPSX's `:328–335`: the halfword with GP0(E6h)'s mask bit ORed in, unless the check finds
    /// the pixel under it masked, then the next place, row by row, wrapping at VRAM's edges.
    @inline(__always)
    func uploadPixel(_ pixel: UInt16) {
        if !checksMaskBeforeDrawing || vram[uploadX, uploadY] & 0x8000 == 0 {
            vram[uploadX, uploadY] = pixel | maskWhileDrawing
        }
        uploadX &+= 1
        if uploadX == uploadOriginX &+ uploadWidth {
            uploadX = uploadOriginX
            uploadY &+= 1
        }
    }

    /// GP0(C0h–DFh), ProjectPSX's `:921–943`: the rectangle waits in GPUREAD, GPUSTAT's bit 27 set and
    /// its bit 28 clear until the last word is read.
    func beginDownload() {
        let position = commandBuffer[1], size = Self.transferSize(commandBuffer[2])
        downloadX = Int(position & 0x3FF)
        downloadY = Int((position >> 16) & 0x1FF)
        downloadOriginX = downloadX
        downloadWidth = size.width
        downloadRemaining = size.width * size.height
        readyToSendVRAM = true
        readyForDMABlock = false
    }

    /// GPUREAD's next word of a download, ProjectPSX's `:303–318`: two halfwords, the low one first.
    /// An odd count's last word ends the download; ProjectPSX counts two a word past 0 and never ends it.
    func readVRAMWord() -> UInt32 {
        let low = vram[downloadX, downloadY]
        stepDownload()
        let high = vram[downloadX, downloadY]
        stepDownload()
        downloadRemaining &-= 2
        if downloadRemaining <= 0 { endDownload() }
        return UInt32(high) << 16 | UInt32(low)
    }

    @inline(__always)
    func stepDownload() {
        downloadX &+= 1
        if downloadX == downloadOriginX &+ downloadWidth {
            downloadX = downloadOriginX
            downloadY &+= 1
        }
    }

    func endDownload() {
        downloadRemaining = 0
        readyToSendVRAM = false
        readyForDMABlock = true
    }

    // MARK: - GP0(E1h–E6h): the rendering attributes

    /// GP0(E1h), ProjectPSX's `:984–1002`: the texture page, semi-transparency, colours, dithering,
    /// drawing to the display, the texture disable (only while GP1(09h) allows it) and the textured
    /// rectangles' flips.
    func setDrawMode(_ value: UInt32) {
        drawMode = value & 0x3FFF
        textureXBase = Int(value & 0xF)
        textureYBase = Int((value >> 4) & 0x1)
        semiTransparencyMode = Int((value >> 5) & 0x3)
        textureDepth = Int((value >> 7) & 0x3)
        dithers = (value >> 9) & 0x1 != 0
        drawsToDisplay = (value >> 10) & 0x1 != 0
        textureDisabled = textureDisableAllowed && (value >> 11) & 0x1 != 0
        flipsTexturedRectangleX = (value >> 12) & 0x1 != 0
        flipsTexturedRectangleY = (value >> 13) & 0x1 != 0
    }

    /// A textured polygon's page. psx-spx: it sets GP0(E1h)'s bits 0–8 and 11 and leaves 9, 10, 12 and
    /// 13; ProjectPSX hands it to E1h whole (`:497`), so a textured polygon turns dithering, drawing
    /// to the display and the flips off.
    func applyTexturePage(_ page: UInt32) {
        setDrawMode(drawMode & ~0x09FF | page & 0x09FF)
    }

    /// GP0(E2h), ProjectPSX's `:1004–1020`: the texture window's masks and offsets, in 8-texel steps.
    /// GP1(10h) reads its 20 bits back.
    func setTextureWindow(_ value: UInt32) {
        textureWindowBits = value & 0xF_FFFF
        let maskX = Int(value & 0x1F), maskY = Int((value >> 5) & 0x1F)
        let offsetX = Int((value >> 10) & 0x1F), offsetY = Int((value >> 15) & 0x1F)
        textureWindowPreMaskX = ~(maskX * 8)
        textureWindowPreMaskY = ~(maskY * 8)
        textureWindowPostMaskX = (offsetX & maskX) * 8
        textureWindowPostMaskY = (offsetY & maskY) * 8
    }

    /// GP0(E3h), ProjectPSX's `:1022–1025`: the drawing area's top left, X in bits 0–9 and Y in 10–18.
    func setDrawingAreaTopLeft(_ value: UInt32) {
        drawingAreaLeft = Int(value & 0x3FF)
        drawingAreaTop = Int((value >> 10) & 0x1FF)
    }

    /// GP0(E4h), ProjectPSX's `:1027–1030`: the drawing area's bottom right, inclusive.
    func setDrawingAreaBottomRight(_ value: UInt32) {
        drawingAreaRight = Int(value & 0x3FF)
        drawingAreaBottom = Int((value >> 10) & 0x1FF)
    }

    /// GP0(E5h), ProjectPSX's `:1032–1035`: the drawing offset, two signed 11-bit numbers.
    func setDrawingOffset(_ value: UInt32) {
        drawingOffsetX = Self.signed11(value & 0x7FF)
        drawingOffsetY = Self.signed11((value >> 11) & 0x7FF)
    }

    /// GP0(E6h), ProjectPSX's `:1037–1040`: bit 0 sets the mask bit on every pixel drawn, bit 1 keeps a
    /// masked pixel from being drawn over.
    func setMaskBit(_ value: UInt32) {
        maskWhileDrawing = value & 0x1 != 0 ? 0x8000 : 0
        checksMaskBeforeDrawing = value & 0x2 != 0
    }

    /// An 11-bit field as a signed number, ProjectPSX's `signed11bit` (`:1241`).
    @inline(__always)
    static func signed11(_ value: UInt32) -> Int {
        Int(Int32(bitPattern: value << 21) >> 21)
    }
}
