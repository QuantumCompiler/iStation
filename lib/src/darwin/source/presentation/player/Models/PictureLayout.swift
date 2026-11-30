// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import CoreGraphics
import PresentationStyles

/// Where the player draws the console's picture in its screen, as the design's prototype works it out
/// (`html/main.html`, the player's `pictureStyle`): on the Mac, in the screen less 24 points each side and
/// 96 points of height kept for the HUD, its middle lifted 30 points above the screen's so the HUD stands
/// clear below it; on the iPhone, in the whole screen. Inside that area the picture is as large as the
/// scale allows, in its shape, and centred. Sizes are whole points, as the prototype rounds them.
public enum PictureLayout {
    /// The space kept on the Mac on each side of the picture: 24 points.
    static let sideInset: CGFloat = Metrics.space6
    /// The height kept on the Mac above and below the picture together, the HUD's room included: the
    /// prototype's 72 + 24 points.
    static let verticalInset: CGFloat = Metrics.space10 + Metrics.space8 + Metrics.space6
    /// How far the Mac's picture is lifted, twice over: the prototype's 60-point bottom margin, which
    /// raises the middle of a centred picture by half of it.
    static let lift: CGFloat = Metrics.space10 + Metrics.space5

    /// The area the picture may take in a player's screen `content` in size, before the scale shrinks it.
    public static func area(in content: CGSize) -> CGRect {
        #if os(macOS)
        let width = max(0, content.width - 2 * sideInset)
        let height = max(0, content.height - verticalInset)
        return CGRect(x: sideInset, y: (content.height - lift) / 2 - height / 2, width: width, height: height)
        #else
        return CGRect(origin: .zero, size: CGSize(width: max(0, content.width), height: max(0, content.height)))
        #endif
    }

    /// The picture's size, for a picture of `geometry` drawn at `scale` in `shape` inside `area`'s size:
    /// - Fit the window: the largest of the shape that the area holds.
    /// - Whole multiples: the picture's lines times the largest whole number that fits, as wide as the
    ///   shape makes them — so 320 × 240 and 640 × 480 are whole multiples of their own pixels in either
    ///   shape, and 640 × 240 is drawn as 320 × 240 is in TV shape. Where not even one times fits, the
    ///   picture is fitted rather than cut off.
    public static func size(of geometry: PictureGeometry, in area: CGSize, scale: PictureScale, shape: PictureShape) -> CGSize {
        let aspect = shape == .television ? geometry.displayAspect : geometry.squarePixelAspect
        guard area.width > 0, area.height > 0, aspect > 0, geometry.height > 0 else { return .zero }
        if scale == .wholeMultiples {
            let lines = CGFloat(geometry.height)
            let width = (lines * aspect).rounded()
            let multiple = min(area.width / width, area.height / lines).rounded(.down)
            if multiple >= 1 { return CGSize(width: width * multiple, height: lines * multiple) }
        }
        if area.width / aspect <= area.height {
            return CGSize(width: area.width, height: min(area.height, (area.width / aspect).rounded()))
        }
        return CGSize(width: min(area.width, (area.height * aspect).rounded()), height: area.height)
    }

    /// The picture's frame in a player's screen `content` in size: its size in `area(in:)`, centred there,
    /// its origin on a whole point, as the prototype rounds its `left` and `top`.
    public static func frame(of geometry: PictureGeometry, in content: CGSize, scale: PictureScale, shape: PictureShape) -> CGRect {
        let area = area(in: content)
        let size = size(of: geometry, in: area.size, scale: scale, shape: shape)
        let x = (area.minX + (area.width - size.width) / 2).rounded()
        let y = (area.minY + (area.height - size.height) / 2).rounded()
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}
