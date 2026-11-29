// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if DEBUG
import PresentationStyles
import SwiftUI

/// The previews' settings: each kept in memory and reached through the view-model's initializer and
/// intents (ADR 0021 §3), so no preview reads or writes the person's own settings.
@MainActor
enum PreviewSettings {
    /// The color scheme a preview of `settings` draws in: the one its theme asks the system for
    /// (`Theme.colorScheme(increaseContrast:)`), so Light draws light and Dark dark on any canvas, and
    /// Match the system follows the canvas. High contrast asks for dark: the palette draws its
    /// high-contrast values under the canvas's Increased Contrast variant, as the library's High
    /// contrast preview does, since a preview leaves the app-wide `Theme.applied` alone.
    static func colorScheme(of settings: SettingsViewModel) -> ColorScheme? {
        settings.theme.colorScheme(increaseContrast: false)
    }

    /// Settings over an empty store, then given `theme`, `textSize` and `tab` through their intents.
    static func settings(theme: Theme = .default, textSize: TextSize = .default, tab: SettingsTab = .default) -> SettingsViewModel {
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        settings.choose(theme)
        settings.choose(textSize)
        settings.show(tab)
        return settings
    }

    #if PERSONAL_BUILD
    /// Settings on `tab` with the Personal tab's options as given, through their intents.
    static func settings(tab: SettingsTab, showsDebugDrawer: Bool, keepsBIOSPutchar: Bool) -> SettingsViewModel {
        let settings = settings(tab: tab)
        settings.showDebugDrawer(showsDebugDrawer)
        settings.keepBIOSPutchar(keepsBIOSPutchar)
        return settings
    }
    #endif
}

extension View {
    /// A Settings preview drawn as the app draws Settings: under `appliesSettings(_:)`, in the color
    /// scheme its theme asks for (`PreviewSettings.colorScheme(of:)`).
    func previewed(with settings: SettingsViewModel) -> some View {
        appliesSettings(settings)
            .preferredColorScheme(PreviewSettings.colorScheme(of: settings))
    }
}
#endif
