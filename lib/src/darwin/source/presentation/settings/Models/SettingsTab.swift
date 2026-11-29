// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// One tab of the Settings window, in the window's order, at the design's Today level: Appearance, and in
/// personal builds Personal. Controllers (5j), Video (5g), Audio (5m) and Memory Cards (5k) come with
/// their items. The raw value is what Settings keeps to remember the last tab.
public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    /// The theme and the text size.
    case appearance
    #if PERSONAL_BUILD
    /// The personal build's own options (ADR 0016): it exists only in personal builds, so an App Store
    /// build reads a remembered Personal tab as Appearance.
    case personal
    #endif

    /// The tab Settings opens on the first time, and in place of one this build doesn't have.
    public static let `default`: SettingsTab = .appearance

    /// The tab itself, to list it by.
    public var id: String { rawValue }

    /// The tab's name: its label in the window's toolbar, and the window's title while it shows.
    public var name: String {
        switch self {
        case .appearance: SettingsText.appearance
        #if PERSONAL_BUILD
        case .personal: SettingsText.personal
        #endif
        }
    }
}
