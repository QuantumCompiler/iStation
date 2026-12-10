// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation

/// What Save Screenshot's toast says, as the design writes it: where the screenshot went, with Show in
/// Finder, or, in the same voice, that it couldn't be saved. Each toast is its own, so a toast whose time
/// is up takes away only itself, never a later one.
public struct ScreenshotToast: Sendable, Equatable, Identifiable {
    /// This toast, apart from every other.
    public let id = UUID()
    /// The screenshot written; nil when it couldn't be.
    public let file: URL?

    /// The toast for a screenshot written at `file`.
    static func saved(_ file: URL) -> ScreenshotToast {
        ScreenshotToast(file: file)
    }

    /// The toast for a screenshot that couldn't be written.
    static var couldNotSave: ScreenshotToast {
        ScreenshotToast(file: nil)
    }

    /// What the toast says: "Saved “gpu-test 2026-11-29 at 09.41.12.png” to iStation’s Screenshots
    /// folder.", or that it couldn't be saved and what to do.
    public var text: String {
        guard let file else { return Self.couldNotSaveText }
        return "Saved “\(file.lastPathComponent)” to iStation’s Screenshots folder."
    }

    /// Whether the toast offers Show in Finder: once a screenshot was written.
    public var showsInFinder: Bool { file != nil }

    /// The toast's button, as the design labels it.
    public static let showInFinder = "Show in Finder"

    /// What the toast says when the screenshot couldn't be written.
    static let couldNotSaveText = "The screenshot couldn’t be saved. Check there’s room on the Mac, then try again."

    /// How long a toast stays, as the design's prototype keeps it: five seconds, time to reach its button.
    public static let duration: Duration = .seconds(5)
}
