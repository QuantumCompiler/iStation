// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles

/// What an app sets to draw in a theme setting, worked out apart from AppKit and UIKit so it is tested
/// alone; the apps make the calls, at launch, on every change and whenever the system's Increase
/// Contrast changes (5a's contract, Milestone S):
///
/// 1. `Theme.applied` to `theme`: every palette color reads it each time it is drawn.
/// 2. The system's appearance to `appearance`, so its own controls, menus and fields draw dark or light
///    to match the palette: on macOS `NSApp.appearance` (Aqua, Dark Aqua, or nil to follow), on iOS each
///    window's `overrideUserInterfaceStyle` (light, dark, or unspecified).
/// 3. The contrast to `contrast`: on iOS each window's `traitOverrides.accessibilityContrast`, on macOS
///    SwiftUI's environment, through `appliesSettings(_:)`. Dark and High contrast ask for the same
///    appearance, so without it a move between them would give SwiftUI nothing to draw again for: its
///    views resolve their palette colors again when the contrast they are drawn in changes, and not when
///    `Theme.applied` alone does (measured 2026-11-23, nor when a value of the app's own changes).
/// 4. Every window's own views redrawn, for what AppKit and UIKit draw with the palette themselves.
public struct ThemeApplication: Sendable, Equatable {
    /// What an app asks the system to draw its own parts in.
    public enum Appearance: String, Sendable, CaseIterable {
        /// Whatever the system draws: the choice depends on it.
        case system
        /// Light, whatever the system does.
        case light
        /// Dark, whatever the system does: Dark, High contrast, which is dark-based, and Match the
        /// system while Increase Contrast is on.
        case dark
    }

    /// The contrast the app's views are drawn in: the system's for Match the system, which follows
    /// Increase Contrast; standard for Dark and Light; increased for High contrast — as `styles`' iOS
    /// `Theme.accessibilityContrast` has it, so the system's own controls match the palette too.
    public enum Contrast: String, Sendable, CaseIterable {
        /// Whatever the system's Increase Contrast says.
        case system
        /// Standard, whatever the system does.
        case standard
        /// Increased, whatever the system does.
        case increased

        /// The contrast for `theme`, whatever Increase Contrast is.
        public init(_ theme: Theme) {
            switch theme {
            case .system: self = .system
            case .dark, .light: self = .standard
            case .highContrast: self = .increased
            }
        }
    }

    /// The choice to set `Theme.applied` to.
    public let theme: Theme
    /// What to ask the system for.
    public let appearance: Appearance
    /// The contrast to draw in.
    public let contrast: Contrast

    /// What to set for `theme` while the system's Increase Contrast is `increaseContrast`
    /// (`NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast`,
    /// `UIAccessibility.isDarkerSystemColorsEnabled`). A choice whose drawn theme depends on the system's
    /// appearance follows it; one that doesn't asks for the scheme of the theme it draws, high contrast
    /// being dark-based — so it agrees with `styles`' own `Theme.colorScheme(increaseContrast:)`.
    public init(theme: Theme, increaseContrast: Bool) {
        self.theme = theme
        contrast = Contrast(theme)
        let inLight = theme.resolved(systemIsDark: false, increaseContrast: increaseContrast)
        let inDark = theme.resolved(systemIsDark: true, increaseContrast: increaseContrast)
        if inLight != inDark {
            appearance = .system
        } else {
            appearance = inLight == .light ? .light : .dark
        }
    }
}
