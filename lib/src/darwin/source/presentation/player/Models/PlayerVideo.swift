// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles

/// What Settings › Video says about drawing the picture: its scale and shape, smoothing, and whether the
/// HUD shows the frame counter. The app reads Settings into one each time the player asks, so the player
/// imports no Settings and a change shows at once.
public struct PlayerVideo: Sendable, Equatable {
    /// Fit the window, or the largest whole multiple of the picture that fits.
    public var scale: PictureScale
    /// TV shape (4:3), or square pixels.
    public var shape: PictureShape
    /// Whether the picture is smoothed, bilinear, rather than nearest-neighbour.
    public var smoothing: Bool
    /// Whether the HUD shows "Frame 1,234" while playing.
    public var showsFrameCounter: Bool

    /// The settings as given.
    public init(scale: PictureScale, shape: PictureShape, smoothing: Bool, showsFrameCounter: Bool) {
        self.scale = scale
        self.shape = shape
        self.smoothing = smoothing
        self.showsFrameCounter = showsFrameCounter
    }

    /// Settings › Video's defaults: Fit the window, TV shape (4:3), no smoothing, the frame counter shown.
    /// A player made without the app's settings — the iOS app's until its Settings (5n), the previews' —
    /// draws by them.
    public static let `default` = PlayerVideo(scale: .default, shape: .default, smoothing: false, showsFrameCounter: true)
}
