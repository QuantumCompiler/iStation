// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// What the macOS app's About panel says, as the design's `Mac-About` board has it: the app's name, its
/// version and build from the bundle ("Version 0.1.0 (2)"), and in its credits the build routine that
/// made it and what it plays. The app shows it in the system's standard About panel; its words are the
/// design's.
public struct About: Sendable, Equatable {
    /// The app's name, the panel's title: the design's, in either routine.
    public static let name = "iStation"
    /// The app menu's item that opens the panel.
    public static let menuItem = "About iStation"
    /// What the app plays, under the routine.
    public static let plays = "Plays PS1 games. PS2 games come in a later version."
    /// What the panel says of a version or build the bundle doesn't name.
    public static let unknown = "Unknown"

    /// The version, `CFBundleShortVersionString`: "0.1.0".
    public let version: String
    /// The build, `CFBundleVersion`: "2".
    public let build: String
    /// Whether the personal routine made the app; the App Store routine otherwise.
    public let isPersonalBuild: Bool

    /// About for a version and build, made by the personal routine or the App Store one.
    public init(version: String, build: String, isPersonalBuild: Bool) {
        self.version = version
        self.build = build
        self.isPersonalBuild = isPersonalBuild
    }

    /// About as a bundle's information dictionary gives the version and build; a missing one reads
    /// "Unknown", never a made-up number.
    public init(info: [String: Any], isPersonalBuild: Bool) {
        self.init(
            version: info["CFBundleShortVersionString"] as? String ?? Self.unknown,
            build: info["CFBundleVersion"] as? String ?? Self.unknown,
            isPersonalBuild: isPersonalBuild
        )
    }

    /// The version line, as the panel and the design write it: "Version 0.1.0 (2)".
    public var versionLine: String { "Version \(version) (\(build))" }

    /// The build routine that made the app: "Personal build: never distributed" or "App Store build".
    public var routine: String {
        isPersonalBuild ? "Personal build: never distributed" : "App Store build"
    }

    /// The panel's credits: the routine, then what the app plays, a line each.
    public var credits: String { "\(routine)\n\(Self.plays)" }
}
