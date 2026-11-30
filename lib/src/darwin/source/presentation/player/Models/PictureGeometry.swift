// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import CoreGraphics
import PresentationStyles

/// The shape of the console's picture in one display mode: its size in pixels, and the aspect a
/// television shows it at. Every PS1 mode — 256, 320, 368, 512 or 640 pixels wide, 240 lines or 480
/// interlaced — fills the same 4:3 screen, so what changes from mode to mode is the shape of its pixels:
/// square at 320 × 240 and 640 × 480, half as wide as they are tall at 640 × 240. Settings › Video's
/// scale and shape (`PictureLayout`) build on it.
public struct PictureGeometry: Sendable, Equatable {
    /// The picture's width in pixels.
    public let width: Int
    /// The picture's height in lines.
    public let height: Int

    /// The geometry of a picture `width` pixels wide and `height` lines tall.
    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    /// The aspect the picture is shown at, its width over its height: a 4:3 television's in every mode,
    /// `Metrics.screenAspectRatio`.
    public var displayAspect: CGFloat { Metrics.screenAspectRatio }

    /// The aspect the picture would have with square pixels: its width ÷ its height, which is 4:3 only at
    /// 320 × 240 and 640 × 480.
    public var squarePixelAspect: CGFloat { CGFloat(width) / CGFloat(height) }

    /// How wide each pixel is drawn against its height, so the picture fills a 4:3 screen: 1 where its
    /// pixels are square, 1.25 at 256 × 240, 0.5 at 640 × 240.
    public var pixelAspect: CGFloat { displayAspect / squarePixelAspect }
}
