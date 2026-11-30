// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import PresentationStyles
import Testing

/// The shared converter from the console's raw rows to RGBA, checked against values worked out by hand:
/// 15-bit fields widened as `(c << 3) | (c >> 2)`, the mask bit ignored, 24-bit bytes as they are,
/// alpha always 255, rows read `bytesPerRow` apart, and short or empty input refused.
@Suite struct RGBAConversionTests {
    @Test func fifteenBitPrimariesWidenToFullChannels() {
        // Red 31 (0x001F), green 31 (0x03E0), blue 31 (0x7C00), black (0x0000), little-endian.
        let rows: [UInt8] = [0x1F, 0x00, 0xE0, 0x03, 0x00, 0x7C, 0x00, 0x00]
        let rgba = RGBAConversion.rgba(rows, width: 4, height: 1, bytesPerRow: 8, depth: .fifteenBit)
        #expect(rgba == [255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 0, 0, 0, 255])
    }

    @Test func fifteenBitFieldsWidenAsTheShaderDoesAndTheMaskBitIsIgnored() {
        // Red 1, green 2, blue 16, mask bit set: 1 | 2 << 5 | 16 << 10 | 0x8000 = 0xC041.
        // Widened: 1 → 8 | 0 = 8; 2 → 16 | 0 = 16; 16 → 128 | 4 = 132. Red 15 alone, 0x000F: 120 | 3 = 123.
        let rows: [UInt8] = [0x41, 0xC0, 0x0F, 0x00]
        let rgba = RGBAConversion.rgba(rows, width: 2, height: 1, bytesPerRow: 4, depth: .fifteenBit)
        #expect(rgba == [8, 16, 132, 255, 123, 0, 0, 255])
    }

    @Test func twentyFourBitBytesAreCopiedWithOpaqueAlpha() {
        let rows: [UInt8] = [1, 2, 3, 4, 5, 6, 250, 251, 252, 7, 8, 9]
        let rgba = RGBAConversion.rgba(rows, width: 2, height: 2, bytesPerRow: 6, depth: .twentyFourBit)
        #expect(rgba == [1, 2, 3, 255, 4, 5, 6, 255, 250, 251, 252, 255, 7, 8, 9, 255])
    }

    @Test func rowsAreReadBytesPerRowApartAndThePaddingSkipped() {
        // One 15-bit pixel a row, each row 4 bytes: red, then two padding bytes, then blue.
        let rows: [UInt8] = [0x1F, 0x00, 0xAA, 0xAA, 0x00, 0x7C]
        #expect(RGBAConversion.rgba(rows, width: 1, height: 2, bytesPerRow: 4, depth: .fifteenBit) == [255, 0, 0, 255, 0, 0, 255, 255])
        // 24-bit, one pixel a row in 4 bytes.
        let deep: [UInt8] = [10, 20, 30, 0, 40, 50, 60]
        #expect(RGBAConversion.rgba(deep, width: 1, height: 2, bytesPerRow: 4, depth: .twentyFourBit) == [10, 20, 30, 255, 40, 50, 60, 255])
    }

    @Test func dataConvertsAsAnArrayDoes() {
        let bytes: [UInt8] = [0xE0, 0x03]
        #expect(RGBAConversion.rgba(Data(bytes), width: 1, height: 1, bytesPerRow: 2, depth: .fifteenBit) == [0, 255, 0, 255])
    }

    @Test func shortOrEmptyInputIsRefused() {
        let rows = [UInt8](repeating: 0, count: 11)
        #expect(RGBAConversion.rgba(rows, width: 2, height: 2, bytesPerRow: 6, depth: .twentyFourBit) == nil, "one byte short")
        #expect(RGBAConversion.rgba(rows, width: 0, height: 1, bytesPerRow: 0, depth: .fifteenBit) == nil, "no width")
        #expect(RGBAConversion.rgba(rows, width: 1, height: 0, bytesPerRow: 2, depth: .fifteenBit) == nil, "no height")
        #expect(RGBAConversion.rgba(rows, width: 2, height: 1, bytesPerRow: 3, depth: .fifteenBit) == nil, "a row shorter than its pixels")
        #expect(RGBAConversion.rgba(rows, width: 2, height: 2, bytesPerRow: 4, depth: .fifteenBit)?.count == 16, "exactly enough")
    }

    @Test func eachDepthKnowsItsPixelsBytes() {
        #expect(PixelDepth.fifteenBit.bytesPerPixel == 2)
        #expect(PixelDepth.twentyFourBit.bytesPerPixel == 3)
    }

    @Test func theVideoChoicesAreNamedAsTheDesignNamesThem() {
        #expect(PictureScale.allCases.map(\.name) == ["Fit the window", "Whole multiples"])
        #expect(PictureShape.allCases.map(\.name) == ["TV shape (4:3)", "Square pixels"])
        #expect(PictureScale.default == .fit && PictureShape.default == .television)
    }
}
