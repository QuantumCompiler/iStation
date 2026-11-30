// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// How the player scales the console's picture: Settings › Video's Scale, which Settings keeps and the
/// player draws by, so both name it from here, as they name `Theme`. The raw value is what Settings keeps.
public enum PictureScale: String, CaseIterable, Identifiable, Sendable {
    /// As large as the window holds, in the picture's shape. The default.
    case fit
    /// The largest whole multiple of the picture's size that the window holds, so every console pixel
    /// takes the same number of screen pixels.
    case wholeMultiples

    /// The setting a person starts with, and the one an unknown stored value reads as.
    public static let `default`: PictureScale = .fit

    /// The choice itself, to list it by.
    public var id: String { rawValue }

    /// The choice's name in Settings › Video, as the design writes it.
    public var name: String {
        switch self {
        case .fit: "Fit the window"
        case .wholeMultiples: "Whole multiples"
        }
    }
}

/// The shape the player draws the console's picture in: Settings › Video's Shape. The raw value is what
/// Settings keeps.
public enum PictureShape: String, CaseIterable, Identifiable, Sendable {
    /// A television's 4:3, whatever the display mode. The default.
    case television
    /// Every console pixel square: the picture's width ÷ its height, 4:3 only at 320 × 240 and 640 × 480.
    case squarePixels

    /// The setting a person starts with, and the one an unknown stored value reads as.
    public static let `default`: PictureShape = .television

    /// The choice itself, to list it by.
    public var id: String { rawValue }

    /// The choice's name in Settings › Video, as the design writes it.
    public var name: String {
        switch self {
        case .television: "TV shape (4:3)"
        case .squarePixels: "Square pixels"
        }
    }
}
