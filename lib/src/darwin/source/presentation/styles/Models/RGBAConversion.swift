// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import CoreGraphics
import Foundation

/// How many bits a pixel of the console's raw rows takes: 15 in 2 bytes, or 24 in 3. A plain value, so
/// `styles` reads a picture's rows without knowing the core that cut them.
public enum PixelDepth: Sendable, Equatable {
    /// 2 bytes a pixel, little-endian: red in bits 0–4, green 5–9, blue 10–14, bit 15 the mask bit,
    /// which is no part of the colour.
    case fifteenBit
    /// 3 bytes a pixel: red, then green, then blue.
    case twentyFourBit

    /// The bytes one pixel takes: 2 at 15 bits, 3 at 24.
    public var bytesPerPixel: Int { self == .fifteenBit ? 2 : 3 }
}

/// The one converter from the console's raw 15- or 24-bit rows to RGBA, 8 bits a channel, which
/// everything that writes or shows a picture off the screen's hot path shares (ADR 0023's bar): Save
/// Screenshot, the VRAM tab and the save states' thumbnails. The screen itself converts in
/// `FrameView`'s shader, and widens 15-bit colour the same way, so a screenshot matches what was drawn.
public enum RGBAConversion {
    /// `width` × `height` pixels of `rows` — top first, each row starting `bytesPerRow` bytes after the
    /// one before — at `depth`, as RGBA bytes, 4 a pixel, rows top first with nothing between them. A
    /// 15-bit channel `c` is widened to 8 bits as `(c << 3) | (c >> 2)`, so 0 stays 0 and 31 becomes
    /// 255; alpha is always 255. Nil when a size isn't positive, a row is shorter than its pixels, or
    /// `rows` ends before the last pixel.
    public static func rgba(
        _ rows: some ContiguousBytes, width: Int, height: Int, bytesPerRow: Int, depth: PixelDepth
    ) -> [UInt8]? {
        guard width > 0, height > 0, bytesPerRow >= width * depth.bytesPerPixel else { return nil }
        let needed = (height - 1) * bytesPerRow + width * depth.bytesPerPixel
        return rows.withUnsafeBytes { source -> [UInt8]? in
            guard source.count >= needed else { return nil }
            var out = [UInt8](repeating: 255, count: width * height * 4)
            out.withUnsafeMutableBufferPointer { target in
                var o = 0
                for y in 0..<height {
                    var i = y * bytesPerRow
                    switch depth {
                    case .fifteenBit:
                        for _ in 0..<width {
                            let value = UInt16(source[i]) | UInt16(source[i + 1]) << 8
                            target[o] = widen(value)
                            target[o + 1] = widen(value >> 5)
                            target[o + 2] = widen(value >> 10)
                            i += 2
                            o += 4
                        }
                    case .twentyFourBit:
                        for _ in 0..<width {
                            target[o] = source[i]
                            target[o + 1] = source[i + 1]
                            target[o + 2] = source[i + 2]
                            i += 3
                            o += 4
                        }
                    }
                }
            }
            return out
        }
    }

    /// `rgba` — `width` × `height` pixels, 4 bytes each, rows top first with nothing between them, as
    /// `rgba(_:width:height:bytesPerRow:depth:)` makes them — as an opaque sRGB image, for a PNG to be
    /// written from or a view to draw. Nil when a size isn't positive or `rgba` holds too few bytes.
    public static func image(_ rgba: [UInt8], width: Int, height: Int) -> CGImage? {
        guard width > 0, height > 0, rgba.count >= width * height * 4,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(rgba.prefix(width * height * 4)) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }

    /// The low 5 bits of `value` widened to 8: `(c << 3) | (c >> 2)`.
    @inline(__always)
    private static func widen(_ value: UInt16) -> UInt8 {
        let c = UInt8(truncatingIfNeeded: value & 31)
        return c << 3 | c >> 2
    }
}
