// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2019 Pedro Cortés
// SPDX-FileCopyrightText: 2026 iStation contributors
// Ported from BluestormDNA/ProjectPSX/ProjectPSX/Devices/GPU/GPU.cs — Copyright (c) 2019 Pedro Cortés

/// The GPU: its timing, GPUSTAT, GPUREAD and the GP1 display commands (this file), GP0's commands and
/// transfers (`GPUCommands.swift`), the rasterizer (`GPURasterizer.swift`) and VRAM (`VRAM.swift`). Its
/// stored state lives here, since an extension can't hold any.
///
/// Where its timing departs from ProjectPSX: the vertical blank — its interrupt and the console's frame
/// — starts at GP1(07h)'s Y2 (psx-spx), not at the field's end; and Y2 is 0FFh at power-on and after
/// GP1(00h), with the first field's blank no earlier than line 255. That follows SwanStation's recorded
/// RAM over psx-spx's 010h + 240: the user's call (8d, 2026-11-30), since psx-spx's 100h shifts every
/// frame's end by a line and RAM then differs from frame 0 on every image.
public final class GPU {
    // Every stored `var` is `@exclusivity(unchecked)`: the console ticks the GPU and reads its sync every
    // slice, DMA hands GP0 a word at a time, and a checked access costs each of them (ADR 0015 §4).

    /// Video cycles per scanline and scanlines per field without interlace: NTSC, 3413 × 263 (psx-spx,
    /// "GPU Timings"). An interlaced field is 262.5 lines, counted as 263 and 262 in turn.
    @exclusivity(unchecked) public private(set) var horizontalTiming = 3413
    /// Scanlines per field without interlace, 263 (NTSC) or 314 (PAL).
    @exclusivity(unchecked) public private(set) var verticalTiming = 263
    /// The scanline the beam is on, from 0 at the field's start.
    @exclusivity(unchecked) public private(set) var scanline = 0
    /// Time into the scanline, in a unit that makes both clocks whole (`cpuCycleLength`,
    /// `videoCycleLength`), so no time is lost. ProjectPSX divides on every tick and drops the remainder.
    @exclusivity(unchecked) var lineTime = 0
    /// Whether this interlaced field is the shorter of the pair. ProjectPSX counts every field whole.
    @exclusivity(unchecked) var shortField = false
    /// GP1(08h) ended a field outside `tick`, by shortening the line the beam was past: the bus takes it
    /// as the vertical blank.
    @exclusivity(unchecked) var fieldEndedByDisplayMode = false

    // MARK: The display (GP1)

    @exclusivity(unchecked) var interlaceField = true
    @exclusivity(unchecked) var reverse = false
    /// GPUSTAT's bit 15: GP0(E1h)'s bit 11, which takes only while GP1(09h) allows it (ProjectPSX's).
    @exclusivity(unchecked) var textureDisabled = false
    /// GP1(09h)'s bit 0. psx-spx: GP1(00h) leaves it.
    @exclusivity(unchecked) var textureDisableAllowed = false
    /// GP1(08h)'s bits 0–1, GPUSTAT's 17–18: 256, 320, 512 or 640 pixels wide (psx-spx). The width
    /// they make is `horizontalResolution`.
    @exclusivity(unchecked) var horizontalResolution1: UInt32 = 0
    /// GP1(08h)'s bit 6, GPUSTAT's 16: 368 pixels wide, whatever `horizontalResolution1` holds (psx-spx).
    @exclusivity(unchecked) var horizontalResolution2: UInt32 = 0
    /// The dot clock's divider for the horizontal resolution, kept with it.
    @exclusivity(unchecked) var dotDivider = 10
    /// GP1(08h)'s bit 2, GPUSTAT's 19, as written: 480 lines, but only with interlace, bit 5
    /// (`verticalResolution`). `tick` reads the bit alone, as ProjectPSX does.
    @exclusivity(unchecked) var verticalResolution480 = false
    @exclusivity(unchecked) var isPAL = false
    /// GP1(08h)'s bit 4: the display area is 24 bits a pixel rather than 15.
    @exclusivity(unchecked) public internal(set) var is24Bit = false
    @exclusivity(unchecked) var verticalInterlace = false
    /// GP1(03h)'s bit 0: the display is blanked. True from power-on and after GP1(00h).
    @exclusivity(unchecked) public internal(set) var displayDisabled = true
    @exclusivity(unchecked) var interruptRequested = false
    @exclusivity(unchecked) var dmaDirection: UInt32 = 0
    @exclusivity(unchecked) var oddLine = false
    @exclusivity(unchecked) var displayModeBits: UInt32 = 0xFFFF_FFFF
    /// GP1(05h)'s start of the display area in VRAM: the halfword column, 0–1023.
    @exclusivity(unchecked) public internal(set) var displayStartX: UInt32 = 0
    /// GP1(05h)'s start of the display area in VRAM: the row, 0–511.
    @exclusivity(unchecked) public internal(set) var displayStartY: UInt32 = 0
    /// GP1(06h)'s horizontal display range, in video cycles from the line's start: where it begins.
    @exclusivity(unchecked) var displayX1: UInt32 = 0x200
    /// GP1(06h)'s horizontal display range: where it ends.
    @exclusivity(unchecked) var displayX2: UInt32 = 0xC00
    /// GP1(07h)'s vertical display range, in scanlines from the field's start: where it begins.
    @exclusivity(unchecked) public internal(set) var displayY1: UInt32 = 0x010
    /// GP1(07h)'s vertical display range: where it ends, and where the vertical blank starts. psx-spx's
    /// GP1(00h) sets 010h + 240; SwanStation's recorded RAM put the blank at line 255 at power-on and
    /// after GP1(00h) alike, so both set 0FFh: the user's call over psx-spx (8d, 2026-11-30).
    @exclusivity(unchecked) public internal(set) var displayY2: UInt32 = 0x0FF
    /// The first field since power-on, whose vertical blank SwanStation's recorded RAM puts at line 255
    /// or Y2, the later (8d, 2026-11-30): a Y2 written before line 255 takes effect from the next field.
    @exclusivity(unchecked) var isFirstField = true
    /// The vertical blank started since the bus last took it (`PS1Bus.endSlice`): its interrupt is due.
    /// A frame can end without it, where Y2 is past the field (`tick`).
    @exclusivity(unchecked) var verticalBlankInterruptDue = false

    // MARK: GP0's buffer and transfers (`GPUCommands.swift`)

    /// VRAM, allocated with the GPU.
    let vram = VRAM()
    /// The words of the GP0 command being gathered: fixed storage, as many as the longest command
    /// (twelve, a shaded textured quad) and ProjectPSX's sixteen. Allocated once.
    let commandBuffer: UnsafeMutablePointer<UInt32>
    static var commandBufferCapacity: Int { 16 }
    /// Where GP0's next word goes.
    @exclusivity(unchecked) var gp0Mode = GP0Mode.command
    /// The gathered command's opcode, its length in words, and how many have come.
    @exclusivity(unchecked) var command: UInt32 = 0
    @exclusivity(unchecked) var commandSize = 1
    @exclusivity(unchecked) var commandCount = 0
    /// A polyline after its first segment: its first word, its last vertex and that vertex's colour, the
    /// next vertex's colour once a shaded polyline has sent it, and whether it has.
    @exclusivity(unchecked) var polylineCommand: UInt32 = 0
    @exclusivity(unchecked) var polylineVertex: UInt32 = 0
    @exclusivity(unchecked) var polylineColor: UInt32 = 0
    @exclusivity(unchecked) var polylineNextColor: UInt32 = 0
    @exclusivity(unchecked) var polylineAwaitsVertex = false
    /// GP0(A0h)'s upload: the next halfword's place, the rectangle's left edge and width, and the
    /// halfwords still to come.
    @exclusivity(unchecked) var uploadX = 0
    @exclusivity(unchecked) var uploadY = 0
    @exclusivity(unchecked) var uploadOriginX = 0
    @exclusivity(unchecked) var uploadWidth = 0
    @exclusivity(unchecked) var uploadRemaining = 0
    /// GP0(C0h)'s download through GPUREAD, likewise. ProjectPSX shares one transfer between the two,
    /// so an upload sent during a download moves it; here each keeps its own. That is iStation's
    /// reading: psx-spx doesn't say whether the two share a position.
    @exclusivity(unchecked) var downloadX = 0
    @exclusivity(unchecked) var downloadY = 0
    @exclusivity(unchecked) var downloadOriginX = 0
    @exclusivity(unchecked) var downloadWidth = 0
    @exclusivity(unchecked) var downloadRemaining = 0
    /// GPUREAD's latch: GP1(10h)'s last answer.
    @exclusivity(unchecked) var latchedRead: UInt32 = 0

    // MARK: GP0's settings, E1h–E6h (`GPUCommands.swift`), which the rasterizer reads

    /// GP0(E1h)'s bits 0–13, as last set by it or a textured polygon's page; GPUSTAT shows bits 0–10.
    @exclusivity(unchecked) var drawMode: UInt32 = 0
    /// The texture page's base: X in 64-halfword steps (0–15), Y in 256-line steps (0–1).
    @exclusivity(unchecked) var textureXBase = 0
    @exclusivity(unchecked) var textureYBase = 0
    /// psx-spx's semi-transparency: 0 B/2+F/2, 1 B+F, 2 B−F, 3 B+F/4.
    @exclusivity(unchecked) var semiTransparencyMode = 0
    /// The texture page's colours: 0 4-bit, 1 8-bit, 2 15-bit (3 reserved).
    @exclusivity(unchecked) var textureDepth = 0
    @exclusivity(unchecked) var dithers = false
    @exclusivity(unchecked) var drawsToDisplay = false
    @exclusivity(unchecked) var flipsTexturedRectangleX = false
    @exclusivity(unchecked) var flipsTexturedRectangleY = false
    /// GP0(E2h)'s 20 bits, for GP1(10h), and the texture window they make, as ProjectPSX keeps it: a
    /// texel coordinate is `coordinate & 0xFF & preMask | postMask` (psx-spx's formula).
    @exclusivity(unchecked) var textureWindowBits: UInt32 = 0
    @exclusivity(unchecked) var textureWindowPreMaskX = ~0
    @exclusivity(unchecked) var textureWindowPreMaskY = ~0
    @exclusivity(unchecked) var textureWindowPostMaskX = 0
    @exclusivity(unchecked) var textureWindowPostMaskY = 0
    /// GP0(E3h) and (E4h)'s drawing area, inclusive, in VRAM's coordinates.
    @exclusivity(unchecked) var drawingAreaLeft = 0
    @exclusivity(unchecked) var drawingAreaTop = 0
    @exclusivity(unchecked) var drawingAreaRight = 0
    @exclusivity(unchecked) var drawingAreaBottom = 0
    /// GP0(E5h)'s drawing offset, −1024 to 1023 each.
    @exclusivity(unchecked) var drawingOffsetX = 0
    @exclusivity(unchecked) var drawingOffsetY = 0
    /// GP0(E6h)'s bit 0 as the bit every drawn pixel ORs in: 0x8000 or 0.
    @exclusivity(unchecked) var maskWhileDrawing: UInt16 = 0
    /// GP0(E6h)'s bit 1: a pixel whose mask bit is set isn't drawn over.
    @exclusivity(unchecked) var checksMaskBeforeDrawing = false

    /// GPUSTAT's bit 26: the GPU is always ready for a command, as in ProjectPSX (`:109`), which
    /// models no command timing.
    let readyForCommand = true
    /// GPUSTAT's bit 27: GP0(C0h)'s VRAM is waiting in GPUREAD.
    @exclusivity(unchecked) var readyToSendVRAM = false
    /// GPUSTAT's bit 28: ready for a DMA block, except while VRAM is being sent (ProjectPSX's).
    @exclusivity(unchecked) var readyForDMABlock = true

    /// A GPU as at power-on: GP1(00h)'s state, and VRAM zeroed.
    public init() {
        commandBuffer = .allocate(capacity: Self.commandBufferCapacity)
        commandBuffer.initialize(repeating: 0, count: Self.commandBufferCapacity)
    }

    deinit { commandBuffer.deallocate() }

    // MARK: - Timing

    /// A CPU cycle and a video cycle in one unit: an NTSC console's 53.693175 MHz video clock against
    /// its 33.8688 MHz CPU clock (psx-spx, "GPU Timings"), 715909:451584 in lowest terms. ProjectPSX
    /// uses nocash's 11/7, which psx-spx gives for the PSone/PAL clock; a console runs its region's.
    static var cpuCycleLength: Int { 715_909 }
    static var videoCycleLength: Int { 451_584 }

    /// `cycles` of the CPU clock as whole video cycles, rounded down. Split in two so that no count a
    /// timer can save up overflows.
    static func videoCycles(_ cycles: Int) -> Int {
        let whole = cycles / videoCycleLength, rest = cycles % videoCycleLength
        return whole &* cpuCycleLength &+ rest &* cpuCycleLength / videoCycleLength
    }

    /// Advances by `cycles` of the CPU clock; true when the console's frame ends: as the vertical blank
    /// starts, which also sets `verticalBlankInterruptDue`, or at the field's end when no blank starts
    /// in it.
    ///
    /// The vertical blank starts as the beam reaches GP1(07h)'s Y2 (psx-spx: Y2 ends the display's
    /// lines), where SwanStation's recorded RAM puts its interrupt and its frame's end too (8d,
    /// 2026-11-30). ProjectPSX raises it at the field's end, whatever Y2 holds. A Y2 past the field's
    /// lines raises no interrupt — psx-spx, GP1(07h): "If Y2 is set to a much too large value, then the
    /// hardware stops to generate vblank interrupts" — but the console still counts its frames by
    /// fields, so its frame ends at the field's end without one.
    func tick(_ cycles: Int) -> Bool {
        lineTime &+= cycles &* Self.cpuCycleLength
        return endLinesPassed()
    }

    /// Ends every line `lineTime` has passed, as `tick` does; true when the console's frame ends. A
    /// display mode whose shorter line the beam is already past ends that line at once.
    func endLinesPassed() -> Bool {
        let lineLength = horizontalTiming &* Self.videoCycleLength
        var fieldEnded = false
        while lineTime >= lineLength {
            lineTime &-= lineLength
            scanline += 1
            if !verticalResolution480 { oddLine = scanline & 0x1 != 0 }
            let blankLine = isFirstField ? max(Int(displayY2), 0xFF) : Int(displayY2)
            if scanline == blankLine && scanline < fieldLines {
                fieldEnded = true
                verticalBlankInterruptDue = true
            }
            if scanline >= fieldLines {
                isFirstField = false
                // The field's end: the frame's where Y2 is past it, with no interrupt (psx-spx); where Y2
                // is 0, the vertical blank's, at the next field's first line.
                if blankLine >= fieldLines { fieldEnded = true }
                if blankLine == 0 {
                    fieldEnded = true
                    verticalBlankInterruptDue = true
                }
                scanline = 0
                shortField = verticalInterlace && !shortField
                if verticalInterlace && verticalResolution480 {
                    oddLine.toggle()
                    interlaceField = !oddLine
                } else if verticalInterlace {
                    // psx-spx: bit 13 is the field whenever interlace is on, 240 lines included, where
                    // `oddLine` follows the scanline instead; ProjectPSX drives it only at 480 lines.
                    interlaceField.toggle()
                }
            }
        }
        return fieldEnded
    }

    /// CPU cycles, at least 1, until the vertical blank starts (`endLinesPassed`), rounded up: where the
    /// console ends a slice, so a frame ends at the instruction its blank comes in, as SwanStation's
    /// frames do (8d, 2026-11-30).
    @usableFromInline var cyclesToVerticalBlank: Int {
        let blankLine = isFirstField ? max(Int(displayY2), 0xFF) : Int(displayY2)
        let lines = blankLine < fieldLines && blankLine > scanline ? blankLine - scanline
            : blankLine < fieldLines && blankLine != 0 ? fieldLines - scanline + blankLine
            : fieldLines - scanline
        let units = lines &* horizontalTiming &* Self.videoCycleLength &- lineTime
        return max(1, (units &+ Self.cpuCycleLength &- 1) / Self.cpuCycleLength)
    }

    /// The current field's scanlines: psx-spx's 263 (NTSC) or 314 (PAL), and with interlace 262.5 or
    /// 312.5, as a longer and a shorter field in turn. ProjectPSX counts 263 or 314 either way.
    var fieldLines: Int {
        guard verticalInterlace else { return verticalTiming }
        return (isPAL ? 313 : 263) - (shortField ? 1 : 0)
    }

    /// Outside the display's vertical range: the timers' vertical blank, and GPUSTAT's bit 31 reads 0.
    /// It starts at line Y2, the line the vertical blank's interrupt comes at (`endLinesPassed`), so the
    /// timers and the interrupt agree: psx-spx's Y2 ends the display, its last line Y2 − 1.
    var inVerticalBlank: Bool { UInt32(scanline) < displayY1 || UInt32(scanline) >= displayY2 }

    /// The dot clock's divider and the blanks, for timers 0 and 1.
    var videoSync: VideoSync {
        let videoCycles = UInt32(truncatingIfNeeded: lineTime / Self.videoCycleLength)
        return VideoSync(
            dotDivider: dotDivider,
            hblank: videoCycles < displayX1 || videoCycles > displayX2,
            vblank: inVerticalBlank
        )
    }

    /// CPU cycles, at least 1, until `videoSync`'s blanks can next change: the horizontal blank's end
    /// at X1 or its start past X2, or the line's end, where the vertical blank changes. Rounded up, so
    /// every cycle before it sees the blanks as they are now.
    var cyclesToVideoEdge: Int {
        let videoCycle = lineTime / Self.videoCycleLength
        let blankEnd = Int(displayX1), blankStart = Int(displayX2) &+ 1
        var edge = horizontalTiming
        if blankEnd > videoCycle && blankEnd < edge { edge = blankEnd }
        if blankStart > videoCycle && blankStart < edge { edge = blankStart }
        let units = edge &* Self.videoCycleLength &- lineTime
        // `lineTime` is inside the line, as GP1(08h) wraps it when the line shortens; the guard keeps a
        // step at least a cycle, so the bus's advance always moves.
        return max(1, (units &+ Self.cpuCycleLength &- 1) / Self.cpuCycleLength)
    }

    // MARK: - Registers

    /// The display area's width in pixels from GP1(08h): 256, 320, 368, 512 or 640 (psx-spx). HDS2
    /// means 368 whatever HDS1 holds.
    public var horizontalResolution: Int {
        guard horizontalResolution2 == 0 else { return 368 }
        return switch horizontalResolution1 {
        case 0: 256
        case 1: 320
        case 2: 512
        default: 640
        }
    }

    /// The display area's height in lines from GP1(08h): 480 only when its bit 2 (480 lines) and bit 5
    /// (vertical interlace) are both set, else 240. psx-spx ("GP1(08h) - Display mode") gives bit 2 as
    /// 480 lines "when Bit5=1", so bit 2 without interlace is 240 lines.
    public var verticalResolution: Int { verticalResolution480 && verticalInterlace ? 480 : 240 }

    /// GPUSTAT, 0x1F801814, in psx-spx's bit layout.
    public var status: UInt32 {
        var status: UInt32 = drawMode & 0x7FF
        status |= (maskWhileDrawing != 0 ? 1 : 0) << 11
        status |= (checksMaskBeforeDrawing ? 1 : 0) << 12
        status |= (interlaceField ? 1 : 0) << 13
        status |= (reverse ? 1 : 0) << 14
        status |= (textureDisabled ? 1 : 0) << 15
        status |= horizontalResolution2 << 16
        status |= horizontalResolution1 << 17
        status |= (verticalResolution480 ? 1 : 0) << 19
        status |= (isPAL ? 1 : 0) << 20
        status |= (is24Bit ? 1 : 0) << 21
        status |= (verticalInterlace ? 1 : 0) << 22
        status |= (displayDisabled ? 1 : 0) << 23
        status |= (interruptRequested ? 1 : 0) << 24
        status |= (dmaRequest ? 1 : 0) << 25
        status |= (readyForCommand ? 1 : 0) << 26
        status |= (readyToSendVRAM ? 1 : 0) << 27
        status |= (readyForDMABlock ? 1 : 0) << 28
        status |= dmaDirection << 29
        // psx-spx: bit 31 is always 0 in the vertical blank; ProjectPSX reports the line's parity there too.
        status |= (oddLine && !inVerticalBlank ? 1 : 0) << 31
        return status
    }

    /// GPUSTAT's bit 25, worked out on each read; ProjectPSX works it out only when GP1(04h) is written,
    /// so a download started after it never asks.
    var dmaRequest: Bool {
        switch dmaDirection {
        case 0: false
        case 1, 2: readyForDMABlock
        default: readyToSendVRAM
        }
    }

    /// GPUREAD (0x1F801810): GP0(C0h)'s VRAM while a download runs, else GP1(10h)'s latched answer.
    /// ProjectPSX reads VRAM whenever a transfer has halfwords left, an upload's too.
    func read() -> UInt32 {
        readyToSendVRAM ? readVRAMWord() : latchedRead
    }

    /// A GP1 command (0x1F801814): the display commands.
    func writeGP1(_ value: UInt32) {
        // psx-spx: GP1(40h–FFh) mirror GP1(00h–3Fh); ProjectPSX logs them and waits for console input,
        // as it does for every command it doesn't know, which here are ignored.
        switch (value >> 24) & 0x3F {
        case 0x00: reset()
        case 0x01: resetCommandBuffer()
        case 0x02: interruptRequested = false
        case 0x03: displayDisabled = value & 0x1 != 0
        case 0x04: dmaDirection = value & 0x3
        case 0x05:
            // psx-spx: X is bits 0–9 and Y bits 10–18, any halfword and any line; ProjectPSX masks
            // with 3FEh and 1FEh, dropping bit 0 of each.
            displayStartX = value & 0x3FF
            displayStartY = (value >> 10) & 0x1FF
        case 0x06:
            displayX1 = value & 0xFFF
            displayX2 = (value >> 12) & 0xFFF
        case 0x07:
            displayY1 = value & 0x3FF
            displayY2 = (value >> 10) & 0x3FF
        case 0x08: setDisplayMode(value)
        case 0x09: textureDisableAllowed = value & 0x1 != 0
        case 0x10...0x1F: latchInfo(value)
        default: break
        }
    }

    /// GP1(00h): psx-spx's reset, after which GPUSTAT reads 0x14802000. A download running ends too,
    /// as that value's bits 27 and 28 say; ProjectPSX leaves it. GP1(09h)'s setting stays (psx-spx).
    func reset() {
        resetCommandBuffer()
        interruptRequested = false
        displayDisabled = true
        dmaDirection = 0
        displayStartX = 0
        displayStartY = 0
        displayX1 = 0x200
        displayX2 = 0xC00
        displayY1 = 0x010
        displayY2 = 0x0FF
        setDisplayMode(0)
        setDrawMode(0)
        setTextureWindow(0)
        setDrawingAreaTopLeft(0)
        setDrawingAreaBottomRight(0)
        setDrawingOffset(0)
        setMaskBit(0)
        endDownload()
    }

    /// GP1(01h): the command buffer emptied, and an upload or a polyline running ended, so GP0's next
    /// word is a command. psx-spx says only that it "Resets the command buffer and CLUT cache"; that an
    /// upload or a polyline ends too is iStation's reading. ProjectPSX empties the buffer only, so an
    /// upload goes on taking words.
    func resetCommandBuffer() {
        commandCount = 0
        gp0Mode = .command
    }

    func setDisplayMode(_ value: UInt32) {
        let bits = value & 0xFF_FFFF
        guard bits != displayModeBits else { return }
        displayModeBits = bits
        horizontalResolution1 = value & 0x3
        verticalResolution480 = value & 0x4 != 0
        isPAL = value & 0x8 != 0
        is24Bit = value & 0x10 != 0
        verticalInterlace = value & 0x20 != 0
        horizontalResolution2 = (value & 0x40) >> 6
        reverse = value & 0x80 != 0
        // psx-spx: HDS2 means 368 pixels, divider 7, whatever HDS1 holds; ProjectPSX indexes its
        // five-entry table with both and runs past its end.
        dotDivider = switch (horizontalResolution2, horizontalResolution1) {
        case (1, _): 7
        case (_, 0): 10
        case (_, 1): 8
        case (_, 2): 5
        default: 4
        }
        // psx-spx: bit 13 reads 1 while interlace is off, on the v2 GPU that GPUSTAT's 0x14802000 at
        // power-on implies, and `tick` flips it field by field while interlace is on, at 240 lines or
        // 480. ProjectPSX sets it to the interlace bit, so a mode without interlace reads 0.
        interlaceField = true
        // The console runs NTSC only (the user's call, 2026-11-07); a PAL mode still counts PAL lines.
        horizontalTiming = isPAL ? 3406 : 3413
        verticalTiming = isPAL ? 314 : 263
        // NTSC to PAL shortens the line: a beam already past PAL's end wraps into the next line now,
        // and the bus raises the field's end if that was the field's last line.
        if endLinesPassed() { fieldEndedByDisplayMode = true }
    }

    /// GP1(10h–1Fh): a setting latched into GPUREAD, by psx-spx's v2 table, its index in bits 0–3 (the
    /// rest mirror it). Indices 0, 1, 6 and 9–0Fh leave the latch as it was.
    func latchInfo(_ value: UInt32) {
        switch value & 0xF {
        // psx-spx: 20 bits; ProjectPSX latches GP0(E2h)'s 24.
        case 0x2: latchedRead = textureWindowBits
        // A divergence: 19 bits, X in 0–9 and Y in 10–18, since GP0(E3h) and (E4h) mask Y to 9 bits to
        // keep the clip inside VRAM; psx-spx's v2 GPU gives 20, its Y in bits 10–19.
        case 0x3: latchedRead = UInt32(drawingAreaTop << 10 | drawingAreaLeft)
        case 0x4: latchedRead = UInt32(drawingAreaBottom << 10 | drawingAreaRight)
        // psx-spx: 22 bits, X in 0–10 and Y in 11–21; ProjectPSX's negative offsets spill into the bits
        // above each.
        case 0x5: latchedRead = UInt32(drawingOffsetY & 0x7FF) << 11 | UInt32(drawingOffsetX & 0x7FF)
        case 0x7: latchedRead = 2 // the GPU's version: the v2 GPU that GPUSTAT's power-on value implies
        case 0x8: latchedRead = 0
        default: break
        }
    }
}

/// Where a GP0 word goes: into a command, to VRAM as an upload's pixels, or on a polyline.
enum GP0Mode {
    case command
    case upload
    case polyline
}
