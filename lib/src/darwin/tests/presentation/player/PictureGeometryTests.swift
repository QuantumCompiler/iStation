// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import CoreGraphics
@testable import PresentationPlayer
import Testing

/// The picture's size and shape in each of the PS1's display modes, and a picture's own.
@Suite struct PictureGeometryTests {
    /// A television's 4:3, as a `CGFloat`.
    static let fourByThree: CGFloat = 4.0 / 3.0

    @Test(arguments: [256, 320, 368, 512, 640], [240, 480])
    func everyModeKeepsItsSizeAndIsShownAtFourByThree(width: Int, height: Int) {
        let geometry = PictureGeometry(width: width, height: height)
        #expect(geometry.width == width)
        #expect(geometry.height == height)
        #expect(geometry.displayAspect == Self.fourByThree, "a television's 4:3 in every mode")
        #expect(geometry.squarePixelAspect == CGFloat(width) / CGFloat(height))
        #expect(abs(geometry.squarePixelAspect * geometry.pixelAspect - Self.fourByThree) < 1e-9, "its pixels drawn to fill 4:3")
    }

    @Test func eachModesPixelsAreDrawnAsWideAsFourByThreeNeeds() {
        // 4 × lines ÷ (3 × width), worked out by hand.
        let modes: [(width: Int, height: Int, pixelAspect: CGFloat)] = [
            (256, 240, 1.25), (320, 240, 1), (368, 240, 960.0 / 1104.0), (512, 240, 0.625), (640, 240, 0.5),
            (256, 480, 2.5), (320, 480, 2), (368, 480, 1920.0 / 1104.0), (512, 480, 1.25), (640, 480, 1),
        ]
        for mode in modes {
            let geometry = PictureGeometry(width: mode.width, height: mode.height)
            #expect(abs(geometry.pixelAspect - mode.pixelAspect) < 1e-9, "\(mode.width) × \(mode.height)")
        }
        #expect(PictureGeometry(width: 320, height: 240).squarePixelAspect == Self.fourByThree, "square pixels at 320 × 240")
        #expect(PictureGeometry(width: 640, height: 480).squarePixelAspect == Self.fourByThree, "and at 640 × 480")
    }

    @Test func aPicturesGeometryIsItsSizeAtEitherDepth() throws {
        let fifteen = try #require(PS1Picture(width: 320, height: 240, depth: .fifteenBit, bytes: [UInt8](repeating: 0, count: 320 * 240 * 2)))
        let fifteenBit = FramePicture(fifteen)
        #expect(fifteenBit.geometry == PictureGeometry(width: 320, height: 240))
        #expect(!fifteenBit.isTwentyFourBit)
        #expect(fifteenBit.bytesPerRow == 640)

        let twentyFour = try #require(PS1Picture(width: 640, height: 480, depth: .twentyFourBit, bytes: [UInt8](repeating: 0, count: 640 * 480 * 3)))
        let twentyFourBit = FramePicture(twentyFour)
        #expect(twentyFourBit.geometry == PictureGeometry(width: 640, height: 480))
        #expect(twentyFourBit.isTwentyFourBit)
        #expect(twentyFourBit.bytesPerRow == 1920)
        #expect(twentyFourBit.withUnsafeBytes(\.count) == 640 * 480 * 3)
        #expect(twentyFourBit == FramePicture(twentyFour), "pictures compare as their console pictures do")
        #expect(twentyFourBit != fifteenBit)
    }

    #if DEBUG
    @Test func thePreviewsPicturesAreBuilt() throws {
        let fifteenBit = try #require(PreviewPictures.fifteenBit, "its bytes fill 320 × 240 at 15 bits")
        #expect(fifteenBit.geometry == PictureGeometry(width: 320, height: 240))
        #expect(!fifteenBit.isTwentyFourBit)
        let twentyFourBit = try #require(PreviewPictures.twentyFourBit, "its bytes fill 320 × 240 at 24 bits")
        #expect(twentyFourBit.geometry == PictureGeometry(width: 320, height: 240))
        #expect(twentyFourBit.isTwentyFourBit)
    }
    #endif
}
