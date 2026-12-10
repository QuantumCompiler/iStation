// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2019 Pedro Cortés
// SPDX-FileCopyrightText: 2026 iStation contributors
// Ported from BluestormDNA/ProjectPSX/ProjectPSX/Devices/GPU/GPU.cs — Copyright (c) 2019 Pedro Cortés

/// The rasterizer: ProjectPSX's polygons (`:447–631`), lines and polylines (`:633–746`) and rectangles
/// (`:748–866`), with their texels (`:945–978`) and semi-transparency (`:1173–1200`). It reads the
/// rendering attributes GP0(E1h)–(E6h) store on the GPU (`GPU.swift`) and writes VRAM through its
/// wrapping subscript. GP0's dispatch (`GPUCommands.swift`) calls one entry point for each draw command
/// once all its words have come, and one for each segment of a polyline as its vertex comes.
///
/// Every pixel written is inside VRAM: a polygon's and a rectangle's are clipped to the drawing area,
/// which GP0(E3h) and (E4h) keep inside it, a line's are tested against it, and every texel, CLUT entry
/// and background read wraps (`VRAM`'s subscript). Every loop is bounded by the drawing area.
///
/// Where it departs from ProjectPSX (psx-spx decides):
/// - One 16-bit VRAM (the decision of 2026-11-29), so colours cross into and out of 15 bits at its edges.
///   A pixel's colour is worked out 8 bits a channel, as ProjectPSX works it out, and written as 15-bit
///   BGR with the mask bit, each channel's low 3 bits dropped. A texel, a CLUT entry and the background a
///   semi-transparent pixel blends over are read as 15 bits and widened as ProjectPSX's
///   `color1555to8888LUT` (`:155–166`) widens them: each channel shifted up 3, bit 15 kept. ProjectPSX
///   draws into a 32-bit copy, so its blend reads back low bits that VRAM never holds.
/// - Dithering, iStation's own from psx-spx's "Dithering" (the decision of 2026-11-29): where GP0(E1h)'s
///   bit 9 asks, psx-spx's 4 × 4 table's offset for the pixel's place in VRAM is added to each 8-bit
///   channel, which is saturated to 0–FFh before its low 3 bits go. psx-spx: a polygon dithers only when
///   Gouraud-shaded or modulated, a line always, a rectangle never. ProjectPSX reads the bit (`:995`) and
///   never applies it.
/// - Where psx-spx is silent, SwanStation's recorded guest-visible VRAM decides (the user's call of
///   2026-11-29; 8d's readings of 2026-11-30, each named where it is made, never from its source):
///   - a triangle's colours and texcoords step across its plane in 12 fraction bits from its leftmost
///     vertex plus a half (`planeSteps`), where ProjectPSX weights the vertices at each pixel and rounds
///     down (`:575–600`);
///   - a pixel is dithered and cut to 15 bits before it is blended, and blended in 5 bits a channel
///     (`plot`), where ProjectPSX blends 8 (`:1173–1200`).
///   - a line steps in fixed point from its left end (`drawLine`), where
///     ProjectPSX steps from its first vertex by Bresenham (`:697–743`) and its colour in floating point.
/// - An untextured pixel's bit 15 is 0, ORed with GP0(E6h)'s (psx-spx, "Mask Bit Setting"). ProjectPSX's
///   flat polygon keeps its command byte in its colour's top byte (`GetRgbColor`, `:1214–1217`), where
///   its mask check (`:567`) finds it set.
/// - A line checks the mask bit (psx-spx: the mask setting affects all rendering commands); ProjectPSX's
///   line doesn't (`:682–746`).
/// - A line is clipped to the drawing area with its right and bottom edges inside, as polygons and
///   rectangles are (psx-spx: GP0(E4h) is the area's bottom-right corner); ProjectPSX's line leaves
///   both edges out (`:724`).
/// - A line whose ends meet draws one pixel in its first colour (psx-spx); ProjectPSX's colour step
///   divides 0 by 0 there (`:718`).
/// - A texel or CLUT entry past VRAM's right edge wraps to its left, as every VRAM access here wraps;
///   ProjectPSX's index runs on into the next row (`:962–976`), and from the last row past VRAM's end.
/// - A textured rectangle flips where GP0(E1h)'s bits 12 and 13 ask, its texcoords stepping down rather
///   than up (psx-spx, "Rectangle Commands": the v2 GPU's, which GP1(10h) reports); ProjectPSX stores
///   the bits (`:998–999`) and never reads them.
extension GPU {
    /// A polygon's vertex as the rasterizer reads it: its position with the drawing offset added
    /// (`:482–483`), its texcoord and its colour, 8 bits a channel. Plain values, so a polygon's
    /// vertices are locals, where ProjectPSX's are `stackalloc` spans (`:465–467`).
    struct RasterVertex {
        var x: Int
        var y: Int
        var u: Int
        var v: Int
        var red: Int
        var green: Int
        var blue: Int
    }

    /// What every pixel of a polygon shares: ProjectPSX's `Primitive` (`:36–45`). The page, the texture's
    /// depth and the semi-transparency mode are the draw mode's, which a textured polygon's page has
    /// already set (`applyTexturePage(_:)`).
    struct RasterPrimitive {
        var isShaded: Bool
        var isTextured: Bool
        var isRawTextured: Bool
        var isSemiTransparent: Bool
        var isDithered: Bool
        var clutX: Int
        var clutY: Int
    }

    // MARK: - Polygons

    /// GP0(20h–3Fh): a polygon, ProjectPSX's `GP0_RenderPolygon` (`:447–509`). `words` holds the
    /// command's words, as many as `GPU.commandSizes` gives its opcode (`words[0] >> 24`): the colour and
    /// command, then each vertex's colour (shaded, from the second vertex on), position and texcoord
    /// (textured). A textured polygon's page has already been applied to the draw mode
    /// (`applyTexturePage(_:)`). A quad is two triangles, of its vertices 1–3 and 2–4 (psx-spx).
    func drawPolygon(_ words: UnsafePointer<UInt32>) {
        let first = words[0]
        let shaded = first & (1 << 28) != 0, textured = first & (1 << 26) != 0
        let raw = textured && first & (1 << 24) != 0
        // A vertex's words: its colour when shaded, its position, its texcoord when textured. A flat
        // polygon's one colour comes first, in the command's word, as a shaded one's first vertex's does.
        let stride = (shaded ? 2 : 1) + (textured ? 1 : 0), start = shaded ? 0 : 1
        // The CLUT is the first vertex's texcoord word's upper half (`:488–492`).
        let palette = textured ? words[start + stride - 1] >> 16 : 0
        let primitive = RasterPrimitive(
            isShaded: shaded,
            isTextured: textured,
            isRawTextured: raw,
            isSemiTransparent: first & (1 << 25) != 0,
            // psx-spx: dithered only when Gouraud-shaded or modulated. A raw texture's texels reach VRAM
            // unchanged, shaded or not, so neither reaches them.
            isDithered: dithers && (textured ? !raw : shaded),
            clutX: Int(palette & 0x3F) << 4,
            clutY: Int((palette >> 6) & 0x1FF)
        )
        let v0 = polygonVertex(words, at: start, shaded: shaded, textured: textured)
        let v1 = polygonVertex(words, at: start + stride, shaded: shaded, textured: textured)
        let v2 = polygonVertex(words, at: start + 2 * stride, shaded: shaded, textured: textured)
        rasterizeTriangle(v0, v1, v2, primitive)
        guard first & (1 << 27) != 0 else { return }
        let v3 = polygonVertex(words, at: start + 3 * stride, shaded: shaded, textured: textured)
        rasterizeTriangle(v1, v2, v3, primitive)
    }

    /// The vertex whose words start at `index`: a flat polygon's colour is the command's.
    @inline(__always)
    func polygonVertex(_ words: UnsafePointer<UInt32>, at index: Int, shaded: Bool, textured: Bool) -> RasterVertex {
        let color = shaded ? words[index] : words[0]
        let positionIndex = shaded ? index + 1 : index
        let position = words[positionIndex]
        let texcoord = textured ? words[positionIndex + 1] : 0
        return RasterVertex(
            x: Self.signed11(position & 0xFFFF) + drawingOffsetX,
            y: Self.signed11(position >> 16) + drawingOffsetY,
            u: Int(texcoord & 0xFF),
            v: Int((texcoord >> 8) & 0xFF),
            red: Int(color & 0xFF),
            green: Int((color >> 8) & 0xFF),
            blue: Int((color >> 16) & 0xFF)
        )
    }

    /// ProjectPSX's `rasterizeTri` (`:511–631`): the triangle's bounding box, clipped to the drawing area,
    /// walked with three edge functions, each pixel drawn where all three are positive, or 0 on a top or
    /// left edge (the top-left rule, `:538–547`). The pixel is sampled at its whole coordinate. A colour
    /// or texcoord is stepped across the plane as SwanStation's recorded VRAM shows (`Self.planeSteps`).
    func rasterizeTriangle(_ v0: RasterVertex, _ second: RasterVertex, _ third: RasterVertex, _ primitive: RasterPrimitive) {
        var v1 = second, v2 = third
        var area = Self.orient2d(v0.x, v0.y, v1.x, v1.y, v2.x, v2.y)
        if area == 0 { return }
        // The vertex the plane steps from: the least X, the later in the command's order on a tie, chosen
        // before the winding swap below reorders them.
        var base = v0
        if v1.x <= base.x { base = v1 }
        if v2.x <= base.x { base = v2 }
        // Wound the other way: two vertices swapped, so each edge function is positive inside.
        if area < 0 {
            swap(&v1, &v2)
            area = -area
        }
        let minX = min(v0.x, min(v1.x, v2.x)), minY = min(v0.y, min(v1.y, v2.y))
        let maxX = max(v0.x, max(v1.x, v2.x)), maxY = max(v0.y, max(v1.y, v2.y))
        // ProjectPSX's size limit (`:530`), which the decision of 2026-11-29 keeps; psx-spx gives 1023
        // across and 511 down.
        if maxX - minX > 1024 || maxY - minY > 512 { return }
        // The drawing area's clip (`:533–536`): the box's right column and bottom row, which only a right
        // or bottom edge reaches, stay out. What is left is inside VRAM.
        let left = max(minX, drawingAreaLeft), top = max(minY, drawingAreaTop)
        let right = min(maxX, drawingAreaRight + 1), bottom = min(maxY, drawingAreaBottom + 1)
        guard left < right, top < bottom else { return }

        let a01 = v0.y - v1.y, b01 = v1.x - v0.x
        let a12 = v1.y - v2.y, b12 = v2.x - v1.x
        let a20 = v2.y - v0.y, b20 = v0.x - v2.x
        let bias0 = Self.isTopLeft(v1.x, v1.y, v2.x, v2.y) ? 0 : -1
        let bias1 = Self.isTopLeft(v2.x, v2.y, v0.x, v0.y) ? 0 : -1
        let bias2 = Self.isTopLeft(v0.x, v0.y, v1.x, v1.y) ? 0 : -1
        var w0Row = Self.orient2d(v1.x, v1.y, v2.x, v2.y, left, top) + bias0
        var w1Row = Self.orient2d(v2.x, v2.y, v0.x, v0.y, left, top) + bias1
        var w2Row = Self.orient2d(v0.x, v0.y, v1.x, v1.y, left, top) + bias2

        // Each value's steps across X and down Y, in 12 fraction bits, and its value at (left, top): the
        // base vertex's, plus a half, stepped there. A value at a pixel is its fixed-point value rounded down.
        let redStep = Self.planeSteps(v0.x, v0.y, v0.red, v1.x, v1.y, v1.red, v2.x, v2.y, v2.red, area)
        let greenStep = Self.planeSteps(v0.x, v0.y, v0.green, v1.x, v1.y, v1.green, v2.x, v2.y, v2.green, area)
        let blueStep = Self.planeSteps(v0.x, v0.y, v0.blue, v1.x, v1.y, v1.blue, v2.x, v2.y, v2.blue, area)
        let uStep = Self.planeSteps(v0.x, v0.y, v0.u, v1.x, v1.y, v1.u, v2.x, v2.y, v2.u, area)
        let vStep = Self.planeSteps(v0.x, v0.y, v0.v, v1.x, v1.y, v1.v, v2.x, v2.y, v2.v, area)
        let dx = left - base.x, dy = top - base.y
        var redRow = base.red << 12 + 1 << 11 + redStep.x * dx + redStep.y * dy
        var greenRow = base.green << 12 + 1 << 11 + greenStep.x * dx + greenStep.y * dy
        var blueRow = base.blue << 12 + 1 << 11 + blueStep.x * dx + blueStep.y * dy
        var uRow = base.u << 12 + 1 << 11 + uStep.x * dx + uStep.y * dy
        var vRow = base.v << 12 + 1 << 11 + vStep.x * dx + vStep.y * dy

        let checksMask = checksMaskBeforeDrawing
        for y in top..<bottom {
            var w0 = w0Row, w1 = w1Row, w2 = w2Row
            var redAt = redRow, greenAt = greenRow, blueAt = blueRow, uAt = uRow, vAt = vRow
            for x in left..<right {
                defer {
                    w0 &+= a12
                    w1 &+= a20
                    w2 &+= a01
                    redAt &+= redStep.x
                    greenAt &+= greenStep.x
                    blueAt &+= blueStep.x
                    uAt &+= uStep.x
                    vAt &+= vStep.x
                }
                guard (w0 | w1 | w2) >= 0 else { continue }
                if checksMask && vram[x, y] & 0x8000 != 0 { continue }
                var red = v0.red, green = v0.green, blue = v0.blue
                if primitive.isShaded {
                    red = min(max(redAt >> 12, 0), 0xFF)
                    green = min(max(greenAt >> 12, 0), 0xFF)
                    blue = min(max(blueAt >> 12, 0), 0xFF)
                }
                var bit15: UInt16 = 0
                var blends = primitive.isSemiTransparent
                if primitive.isTextured {
                    // `texel(u:v:…)` keeps each texcoord's low 8 bits.
                    let texel = texel(u: uAt >> 12, v: vAt >> 12, clutX: primitive.clutX, clutY: primitive.clutY)
                    // psx-spx: a texel of 0000h is fully transparent (`:593`).
                    if texel == 0 { continue }
                    let texelRed = Int(texel & 0x1F) << 3
                    let texelGreen = Int((texel >> 5) & 0x1F) << 3
                    let texelBlue = Int((texel >> 10) & 0x1F) << 3
                    if primitive.isRawTextured {
                        red = texelRed
                        green = texelGreen
                        blue = texelBlue
                    } else {
                        red = Self.modulate(texelRed, red)
                        green = Self.modulate(texelGreen, green)
                        blue = Self.modulate(texelBlue, blue)
                    }
                    // psx-spx: a texel's bit 15 marks it semi-transparent, and is the bit 15 it writes.
                    bit15 = texel & 0x8000
                    blends = blends && bit15 != 0
                }
                plot(x: x, y: y, red: red, green: green, blue: blue, blends: blends, dithers: primitive.isDithered, bit15: bit15)
            }
            w0Row &+= b12
            w1Row &+= b20
            w2Row &+= b01
            redRow &+= redStep.y
            greenRow &+= greenStep.y
            blueRow &+= blueStep.y
            uRow &+= uStep.y
            vRow &+= vStep.y
        }
    }

    /// A value's steps across the triangle's plane, one a pixel across X and one down Y, in 12 fraction
    /// bits, each rounded toward zero: iStation's reading of SwanStation's recorded VRAM (8d, 2026-11-30),
    /// as is stepping from the leftmost vertex plus a half. psx-spx gives no rule for rounding a colour or
    /// texcoord; 8a weighted the three vertices by the edge functions at each pixel and rounded down, one
    /// 5-bit step under SwanStation in places and another texel. `area` is the signed doubled area of the
    /// vertices in the order given, so the steps hold whichever way the triangle is wound.
    @inline(__always)
    static func planeSteps(
        _ x0: Int, _ y0: Int, _ c0: Int, _ x1: Int, _ y1: Int, _ c1: Int, _ x2: Int, _ y2: Int, _ c2: Int, _ area: Int
    ) -> (x: Int, y: Int) {
        let acrossX = (c1 - c0) * (y2 - y0) - (c2 - c0) * (y1 - y0)
        let downY = (c2 - c0) * (x1 - x0) - (c1 - c0) * (x2 - x0)
        return ((acrossX << 12) / area, (downY << 12) / area)
    }

    /// ProjectPSX's `orient2d` (`:980–982`): twice the signed area of a, b, c, positive when c is on
    /// the inside of the edge from a to b in a triangle wound as the rasterizer winds it.
    @inline(__always)
    static func orient2d(_ ax: Int, _ ay: Int, _ bx: Int, _ by: Int, _ cx: Int, _ cy: Int) -> Int {
        (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
    }

    /// ProjectPSX's `isTopLeft` (`:1220`): the edge from a to b is a top edge (level, running right) or a
    /// left one (running up), whose pixels are drawn.
    @inline(__always)
    static func isTopLeft(_ ax: Int, _ ay: Int, _ bx: Int, _ by: Int) -> Bool {
        (ay == by && bx > ax) || by < ay
    }

    // MARK: - Rectangles

    /// GP0(60h–7Fh): a rectangle, ProjectPSX's `GP0_RenderRectangle` and `rasterizeRect` (`:748–866`).
    /// `words` holds the command's words, as for `drawPolygon(_:)`: the colour and command, the position,
    /// the texcoord and CLUT (textured), and the size (variable size, bits 3–4 clear). The texture is the
    /// draw mode's page. psx-spx: a rectangle never dithers.
    func drawRectangle(_ words: UnsafePointer<UInt32>) {
        let first = words[0]
        let textured = first & (1 << 26) != 0
        let raw = textured && first & (1 << 24) != 0
        let semiTransparent = first & (1 << 25) != 0
        let position = words[1]
        var u = 0, v = 0, clutX = 0, clutY = 0
        if textured {
            let texcoord = words[2]
            u = Int(texcoord & 0xFF)
            v = Int((texcoord >> 8) & 0xFF)
            clutX = Int((texcoord >> 16) & 0x3F) << 4
            clutY = Int((texcoord >> 22) & 0x1FF)
        }
        let width: Int, height: Int
        switch (first >> 27) & 0x3 {
        case 0:
            // ProjectPSX's 16-bit signed size (`:790–792`): a size past 7FFFh is negative and draws nothing.
            let size = words[textured ? 3 : 2]
            width = Int(Int16(truncatingIfNeeded: size))
            height = Int(Int16(truncatingIfNeeded: size >> 16))
        case 1: (width, height) = (1, 1)
        case 2: (width, height) = (8, 8)
        default: (width, height) = (16, 16)
        }
        // The position as ProjectPSX takes it (`:767–768`, `:801–802`): 16 bits signed, the offset added,
        // then 11 bits signed; and its far corner in 16 bits (`:808–810`).
        let x = Self.signed11(UInt32(truncatingIfNeeded: Int(Int16(truncatingIfNeeded: position)) + drawingOffsetX))
        let y = Self.signed11(UInt32(truncatingIfNeeded: Int(Int16(truncatingIfNeeded: position >> 16)) + drawingOffsetY))
        let endX = Int(Int16(truncatingIfNeeded: x + width)), endY = Int(Int16(truncatingIfNeeded: y + height))

        // The drawing area's clip (`:816–819`), which leaves only pixels inside VRAM.
        let left = max(x, drawingAreaLeft), top = max(y, drawingAreaTop)
        let right = min(endX, drawingAreaRight + 1), bottom = min(endY, drawingAreaBottom + 1)
        guard left < right, top < bottom else { return }
        // psx-spx: a flip steps the texcoord down rather than up; the clipped columns and rows are
        // stepped past as ProjectPSX steps them (`:821–822`).
        let uStep = textured && flipsTexturedRectangleX ? -1 : 1
        let vStep = textured && flipsTexturedRectangleY ? -1 : 1
        let red = Int(first & 0xFF), green = Int((first >> 8) & 0xFF), blue = Int((first >> 16) & 0xFF)
        let checksMask = checksMaskBeforeDrawing
        var rowV = v + (top - y) * vStep
        for py in top..<bottom {
            var columnU = u + (left - x) * uStep
            for px in left..<right {
                defer { columnU &+= uStep }
                if checksMask && vram[px, py] & 0x8000 != 0 { continue }
                guard textured else {
                    plot(x: px, y: py, red: red, green: green, blue: blue, blends: semiTransparent, dithers: false, bit15: 0)
                    continue
                }
                let texel = texel(u: columnU, v: rowV, clutX: clutX, clutY: clutY)
                // psx-spx: a texel of 0000h is fully transparent (`:839`).
                if texel == 0 { continue }
                var texelRed = Int(texel & 0x1F) << 3
                var texelGreen = Int((texel >> 5) & 0x1F) << 3
                var texelBlue = Int((texel >> 10) & 0x1F) << 3
                if !raw {
                    texelRed = Self.modulate(texelRed, red)
                    texelGreen = Self.modulate(texelGreen, green)
                    texelBlue = Self.modulate(texelBlue, blue)
                }
                let bit15 = texel & 0x8000
                plot(x: px, y: py, red: texelRed, green: texelGreen, blue: texelBlue, blends: semiTransparent && bit15 != 0, dithers: false, bit15: bit15)
            }
            rowV &+= vStep
        }
    }

    // MARK: - Lines

    /// GP0(40h–5Fh): one line segment, ProjectPSX's `rasterizeLine` (`:682–746`), from the `start` vertex
    /// word to the `end` one, its colours 24-bit RGB (equal on a flat line). `command` is the line's
    /// first word, for its flags (bit 25, semi-transparent); a polyline hands each segment in turn.
    /// Both ends drawn (psx-spx). psx-spx gives no line algorithm: its stepping is iStation's reading of
    /// SwanStation's recorded VRAM (8d, 2026-11-30), from its left end, its
    /// minor coordinate in 16 fraction bits and each colour channel in 12; 8a stepped it as ProjectPSX's
    /// Bresenham does (`:697–743`) and its colour in floating point (`interpolate`, `:1223–1232`), a
    /// column over and a step off on steep lines. psx-spx: a line dithers, mono or shaded, where GP0(E1h)
    /// asks.
    func drawLine(command: UInt32, from start: UInt32, to end: UInt32, startColor: UInt32, endColor: UInt32) {
        var x = Self.signed11(start & 0xFFFF), y = Self.signed11(start >> 16)
        let endX = Self.signed11(end & 0xFFFF), endY = Self.signed11(end >> 16)
        // psx-spx: a line longer than 1023 across or 511 down isn't drawn (`:689`).
        if abs(x - endX) > 0x3FF || abs(y - endY) > 0x1FF { return }
        x += drawingOffsetX
        y += drawingOffsetY
        var toX = endX + drawingOffsetX, toY = endY + drawingOffsetY
        var fromColor = startColor, toColor = endColor
        // psx-spx: a line whose ends meet is one pixel in its first colour; ProjectPSX's ratio is 0/0.
        let length = max(abs(toX - x), abs(toY - y))
        // The line runs from its left end, its colours with it — from its second vertex where both share
        // X — so X never steps down.
        if length != 0 && toX <= x {
            swap(&x, &toX)
            swap(&y, &toY)
            swap(&fromColor, &toColor)
        }
        let wide = toX - x >= abs(toY - y)
        let divisor = max(length, 1), yStep = toY < y ? -1 : 1
        // The minor coordinate in 16 fraction bits. Across a wide line, Y's step is rounded away from zero,
        // from a half — less one going up — so a tie rounds away from the start; down a tall one, X's step
        // (never negative) is rounded down, from a half less one, so a tie rounds left.
        let minorStep = wide ? Self.divideAwayFromZero((toY - y) << 16, divisor) : ((toX - x) << 16) / divisor
        var minor = wide ? y << 16 + 1 << 15 - (yStep < 0 ? 1 : 0) : x << 16 + 1 << 15 - 1
        // Each channel in 12 fraction bits from its start plus a half, its step rounded toward zero.
        var red = Int(fromColor & 0xFF) << 12 + 1 << 11
        var green = Int((fromColor >> 8) & 0xFF) << 12 + 1 << 11
        var blue = Int((fromColor >> 16) & 0xFF) << 12 + 1 << 11
        let redStep = ((Int(toColor & 0xFF) - Int(fromColor & 0xFF)) << 12) / divisor
        let greenStep = ((Int((toColor >> 8) & 0xFF) - Int((fromColor >> 8) & 0xFF)) << 12) / divisor
        let blueStep = ((Int((toColor >> 16) & 0xFF) - Int((fromColor >> 16) & 0xFF)) << 12) / divisor
        let semiTransparent = command & (1 << 25) != 0, dithered = dithers, checksMask = checksMaskBeforeDrawing
        let left = drawingAreaLeft, top = drawingAreaTop, right = drawingAreaRight, bottom = drawingAreaBottom
        for step in 0...length {
            let px = wide ? x + step : minor >> 16, py = wide ? minor >> 16 : y + step * yStep
            // The drawing area with its right and bottom edges inside, as psx-spx has it (ProjectPSX's
            // `:724` leaves them out).
            if px >= left && px <= right && py >= top && py <= bottom && !(checksMask && vram[px, py] & 0x8000 != 0) {
                plot(
                    x: px, y: py,
                    red: min(max(red >> 12, 0), 0xFF),
                    green: min(max(green >> 12, 0), 0xFF),
                    blue: min(max(blue >> 12, 0), 0xFF),
                    blends: semiTransparent, dithers: dithered, bit15: 0
                )
            }
            minor &+= minorStep
            red &+= redStep
            green &+= greenStep
            blue &+= blueStep
        }
    }

    /// `value` / `divisor` (positive) rounded away from zero.
    @inline(__always)
    static func divideAwayFromZero(_ value: Int, _ divisor: Int) -> Int {
        value >= 0 ? (value + divisor - 1) / divisor : -((divisor - 1 - value) / divisor)
    }

    // MARK: - Texels and pixels

    /// The texel at texcoord (`u`, `v`) of the draw mode's page, as a 15-bit halfword: ProjectPSX's
    /// `maskTexelAxis` and `getTexel` (`:945–977`). The texture window is applied to each axis within the
    /// page's 256 (psx-spx: `(texcoord AND NOT (mask × 8)) OR ((offset AND mask) × 8)`); a 4-bit texel is
    /// a nibble of its halfword, the lowest first, an 8-bit one a byte, each an index into the CLUT at
    /// (`clutX`, `clutY`); a 15-bit one is the halfword. Depth 3, reserved, reads as 15-bit, as in
    /// ProjectPSX. Every read wraps at VRAM's edges.
    @inline(__always)
    func texel(u: Int, v: Int, clutX: Int, clutY: Int) -> UInt16 {
        let x = u & 0xFF & textureWindowPreMaskX | textureWindowPostMaskX
        let y = v & 0xFF & textureWindowPreMaskY | textureWindowPostMaskY
        let pageX = textureXBase << 6, pageY = (textureYBase << 8) + y
        switch textureDepth {
        case 0:
            let indices = Int(vram[pageX + (x >> 2), pageY])
            return vram[clutX + (indices >> ((x & 3) << 2) & 0xF), clutY]
        case 1:
            let indices = Int(vram[pageX + (x >> 1), pageY])
            return vram[clutX + (indices >> ((x & 1) << 3) & 0xFF), clutY]
        default:
            return vram[pageX + x, pageY]
        }
    }

    /// A texel's channel modulated by the primitive's colour, ProjectPSX's blend (`:603–605`):
    /// psx-spx's texel × colour / 128, so 80h leaves it as it was, saturated at FFh.
    @inline(__always)
    static func modulate(_ texel: Int, _ color: Int) -> Int {
        min((texel * color) >> 7, 0xFF)
    }

    /// A pixel's colour, 8 bits a channel, finished and written at (`x`, `y`), which is inside VRAM:
    /// dithered when `dithers` and cut to 15 bits, then blended over the pixel there when `blends`
    /// (`handleSemiTransp`, `:1173–1200`), each channel in 5 bits, then written with `bit15` and GP0(E6h)'s
    /// mask bit. psx-spx's dithering and semi-transparency sections never name each other: the order, and
    /// blending the 15-bit front colour rather than ProjectPSX's 8-bit one (`:613–619`, `:856–862`,
    /// `:726–732`), are iStation's reading of SwanStation's recorded VRAM (8d, 2026-11-30), which matched
    /// it on every pixel of every mode, dithered and not. 8a blended over 8 bits and then dithered.
    @inline(__always)
    func plot(x: Int, y: Int, red: Int, green: Int, blue: Int, blends: Bool, dithers: Bool, bit15: UInt16) {
        var red = red, green = green, blue = blue
        if dithers {
            let offset = Self.ditherOffset(x: x, y: y)
            red = min(max(red + offset, 0), 0xFF)
            green = min(max(green + offset, 0), 0xFF)
            blue = min(max(blue + offset, 0), 0xFF)
        }
        red >>= 3
        green >>= 3
        blue >>= 3
        if blends {
            let back = Int(vram[x, y]), mode = semiTransparencyMode
            red = Self.blend(back & 0x1F, red, mode)
            green = Self.blend((back >> 5) & 0x1F, green, mode)
            blue = Self.blend((back >> 10) & 0x1F, blue, mode)
        }
        let color = red | green << 5 | blue << 10
        vram[x, y] = UInt16(truncatingIfNeeded: color) | bit15 | maskWhileDrawing
    }

    /// One channel of psx-spx's four semi-transparency modes, as ProjectPSX blends them
    /// (`handleSemiTransp`, `:1173–1200`) but over 5 bits, each saturated to 0–1Fh: 0 B/2 + F/2, 1 B + F,
    /// 2 B − F, 3 B + F/4.
    @inline(__always)
    static func blend(_ back: Int, _ front: Int, _ mode: Int) -> Int {
        switch mode {
        case 0: (back + front) >> 1
        case 1: min(back + front, 0x1F)
        case 2: max(back - front, 0)
        default: min(back + (front >> 2), 0x1F)
        }
    }

    /// psx-spx's dither table, "Dithering", one offset for each place in a 4 × 4 block of VRAM:
    ///
    ///     −4  +0  −3  +1
    ///     +2  −2  +3  −1
    ///     −3  +1  −4  +0
    ///     +3  −1  +2  −2
    ///
    /// Each is stored plus 4, a nibble a place, row by row from the lowest, so the table is a literal and
    /// the per-pixel path reads no global. iStation's own: ProjectPSX has no dithering.
    static var ditherOffsets: UInt64 { 0x2637_4051_3726_5140 }

    /// The dither offset for the pixel at (`x`, `y`) in VRAM.
    @inline(__always)
    static func ditherOffset(x: Int, y: Int) -> Int {
        Int(truncatingIfNeeded: (ditherOffsets >> UInt64((y & 3) << 4 | (x & 3) << 2)) & 0xF) - 4
    }
}
