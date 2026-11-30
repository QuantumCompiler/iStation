// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1

/// One frame's picture as `FrameView` draws it: the console's `PS1Picture` — the display area's rows as
/// VRAM holds them, their mode and the frame it was cut at — carried to the views, which reach Business
/// only through the player's own values (ADR 0023). It holds the picture itself, so making one copies
/// no pixels.
public struct FramePicture: Sendable, Equatable {
    /// The picture as the console cut it.
    let picture: PS1Picture

    /// `picture`, for the screen to draw.
    public init(_ picture: PS1Picture) {
        self.picture = picture
    }

    /// The vertical blank the picture was cut at (`PS1Picture.frame`): each frame's picture has its own,
    /// so a new picture is known by this number alone, never by comparing its bytes.
    public var frame: Int { picture.frame }

    /// The picture's size in pixels, and the aspect it is shown at.
    public var geometry: PictureGeometry {
        PictureGeometry(width: picture.width, height: picture.height)
    }

    /// Whether each pixel takes 24 bits, 3 bytes, rather than 15 bits in 2 bytes.
    public var isTwentyFourBit: Bool { picture.depth == .twentyFourBit }

    /// The bytes one row takes: 2 a pixel at 15 bits, 3 at 24.
    var bytesPerRow: Int { picture.bytesPerRow }

    /// Calls `body` with the rows, top first, each `bytesPerRow` bytes with nothing between them.
    func withUnsafeBytes<Result>(_ body: (UnsafeRawBufferPointer) throws -> Result) rethrows -> Result {
        try picture.bytes.withUnsafeBytes(body)
    }
}
