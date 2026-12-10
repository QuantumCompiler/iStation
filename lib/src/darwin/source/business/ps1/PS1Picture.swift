// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2019 Pedro Cortés
// SPDX-FileCopyrightText: 2026 iStation contributors
// Ported from BluestormDNA/ProjectPSX/ProjectPSX/Host/IHostWindow.cs — Copyright (c) 2019 Pedro Cortés

/// One frame's picture, as the console hands it to the app once a vertical blank: the display area's
/// rows exactly as VRAM holds them, their mode, and the frame it was cut at. The app's Metal shader
/// converts the pixels, so the core keeps no pixel format of the screen's (the decision of 2026-11-22).
///
/// ProjectPSX hands its host all of VRAM and the display's geometry through `IHostWindow` (`Render`,
/// `SetDisplayMode`, `SetVerticalRange`, `SetVRAMStart`), and the host crops it. Here the console cuts
/// the display area itself, as psx-spx describes it (the decision of 2026-11-29): from GP1(05h)'s start
/// in VRAM, wrapping at VRAM's edges; as wide as GP1(08h)'s horizontal resolution; as tall as GP1(07h)'s
/// vertical range in lines, doubled at 480 lines and capped at 240 or 480. The cut is iStation's own.
public struct PS1Picture: Sendable, Equatable {
    /// How the display area's pixels are stored: GP1(08h)'s bit 4 (psx-spx, "GP1(08h) - Display mode").
    public enum Depth: Sendable, Equatable {
        /// 2 bytes a pixel, one VRAM halfword, little-endian: red in bits 0–4, green 5–9, blue 10–14 and
        /// the mask bit 15 (psx-spx, "GPU Video Memory (VRAM)").
        case fifteenBit
        /// 3 bytes a pixel, packed with no padding: red, then green, then blue, so every three
        /// halfwords hold two pixels (psx-spx: "each 6 bytes contain two 24bit pixels").
        case twentyFourBit

        /// The bytes one pixel takes: 2 at 15 bits, 3 at 24.
        public var bytesPerPixel: Int { self == .fifteenBit ? 2 : 3 }
    }

    /// The picture's width in pixels: 256, 320, 368, 512 or 640 from the console.
    public private(set) var width: Int
    /// The picture's height in lines: up to 240, or 480 interlaced.
    public private(set) var height: Int
    /// Whether each pixel is 15 bits or 24.
    public private(set) var depth: Depth
    /// The vertical blank the console cut it at, counted from power-on as `PS1Console.frame` counts
    /// them, so each frame's picture has its own: whoever holds the last picture knows a new one by
    /// this number, never by comparing bytes. A preview's or a test's is whatever it was given.
    public private(set) var frame: Int
    /// The rows, held by reference, so a cut can tell whether anyone else still holds them.
    private var rows: Rows

    /// The rows, top first, each `bytesPerRow` bytes with nothing between them: VRAM's halfwords from
    /// the display area's start, little-endian. A 24-bit row is the same halfwords read as bytes, three
    /// to a pixel.
    public var bytes: [UInt8] { rows.bytes }

    /// The bytes one row takes: `width` times `depth.bytesPerPixel`, so a texture takes the rows as they
    /// are.
    public var bytesPerRow: Int { width * depth.bytesPerPixel }

    /// A picture of `bytes`, `width` × `height` pixels at `depth`, cut at `frame`, for previews and
    /// tests; nil unless both sizes are positive and `bytes` holds exactly `height` rows of `bytesPerRow`.
    public init?(width: Int, height: Int, depth: Depth, bytes: [UInt8], frame: Int = 0) {
        guard width > 0, height > 0, bytes.count == width * depth.bytesPerPixel * height else { return nil }
        self.width = width
        self.height = height
        self.depth = depth
        self.frame = frame
        rows = Rows(bytes)
    }

    /// An empty picture that a console cuts into: its bytes allocated once, as many as the largest
    /// display area (640 × 480 at 24 bits) takes, so a frame no one else holds the last picture of
    /// allocates nothing.
    static func storage() -> PS1Picture {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(640 * 480 * 3)
        return PS1Picture(rows: Rows(bytes))
    }

    private init(rows: Rows) {
        width = 0
        height = 0
        depth = .fifteenBit
        frame = 0
        self.rows = rows
    }

    /// Equal when cut at the same frame in the same mode with the same rows. A picture and its copies
    /// share their rows, which then compare at once.
    public static func == (lhs: PS1Picture, rhs: PS1Picture) -> Bool {
        lhs.frame == rhs.frame && lhs.width == rhs.width && lhs.height == rhs.height && lhs.depth == rhs.depth
            && (lhs.rows === rhs.rows || lhs.rows.bytes == rhs.rows.bytes)
    }

    /// Cuts the display area `gpu` shows into this picture at `frame`: what a console does once a frame,
    /// between frames. False, the picture left as it was, while there is nothing to cut: the display
    /// disabled (GP1(03h)), or a vertical range with no lines (Y2 ≤ Y1).
    ///
    /// Per-pixel code: concrete types, each byte written once. While no one else holds the last picture,
    /// the cut writes over its rows in place, growing or shrinking them within the capacity `storage()`
    /// gave them, and allocates nothing. While someone does — the session always holds the last one — it
    /// writes into new rows of its own, the frame's one allocation, rather than have Swift copy the held
    /// rows first only for the cut to write over every byte of the copy; the held picture stays as it was.
    mutating func cut(from gpu: GPU, at frame: Int) -> Bool {
        let lines = Int(gpu.displayY2) - Int(gpu.displayY1)
        guard !gpu.displayDisabled, lines > 0 else { return false }
        let limit = gpu.verticalResolution
        let height = min(limit == 480 ? lines * 2 : lines, limit)
        let width = gpu.horizontalResolution
        let depth: Depth = gpu.is24Bit ? .twentyFourBit : .fifteenBit
        let rowBytes = width * depth.bytesPerPixel
        let count = rowBytes * height
        if isKnownUniquelyReferenced(&rows) {
            if rows.bytes.count > count {
                rows.bytes.removeLast(rows.bytes.count - count)
            } else if rows.bytes.count < count {
                rows.bytes.append(contentsOf: repeatElement(0, count: count - rows.bytes.count))
            }
            rows.bytes.withUnsafeMutableBytes { Self.copy(from: gpu, rowBytes: rowBytes, height: height, into: $0) }
        } else {
            rows = Rows([UInt8](unsafeUninitializedCapacity: count) { buffer, initialized in
                Self.copy(from: gpu, rowBytes: rowBytes, height: height, into: UnsafeMutableRawBufferPointer(buffer))
                initialized = count
            })
        }
        self.width = width
        self.height = height
        self.depth = depth
        self.frame = frame
        return true
    }

    /// Writes the display area's `height` rows of `rowBytes` into `target`, every byte of it. Each row is
    /// VRAM's halfwords from the start's column: `width` of them at 15 bits, 1.5 × `width` at 24 (every
    /// width is even). Past column 1023 a row goes on from column 0, and past line 511 the lines go on
    /// from line 0.
    private static func copy(from gpu: GPU, rowBytes: Int, height: Int, into target: UnsafeMutableRawBufferPointer) {
        let halfwords = rowBytes / 2
        let startX = Int(gpu.displayStartX), startY = Int(gpu.displayStartY)
        let beforeEdge = min(halfwords, VRAM.width - startX)
        gpu.withVRAM { vram in
            guard let source = vram.baseAddress, let base = target.baseAddress else { return }
            for row in 0..<height {
                let line = source + (((startY + row) & 0x1FF) << 10)
                let out = base + row * rowBytes
                for column in 0..<beforeEdge {
                    out.storeBytes(of: line[startX + column].littleEndian, toByteOffset: column * 2, as: UInt16.self)
                }
                for column in beforeEdge..<halfwords {
                    out.storeBytes(of: line[column - beforeEdge].littleEndian, toByteOffset: column * 2, as: UInt16.self)
                }
            }
        }
    }
}

/// A picture's rows, by reference: a picture and its copies share one, so a console's cut can ask
/// `isKnownUniquelyReferenced` whether anyone else holds the last picture.
///
/// `@unchecked Sendable`: `bytes` is written only by `PS1Picture.cut(from:at:)`, a mutating method,
/// and only while `isKnownUniquelyReferenced` says that picture alone holds these rows; every other
/// holder only reads them, so no two threads ever see a write.
private final class Rows: @unchecked Sendable {
    var bytes: [UInt8]

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }
}
