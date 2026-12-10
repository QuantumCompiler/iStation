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

    /// Settings over an empty store, then given `theme`, `textSize` and `tab` through their intents; in a
    /// personal build, with the app's own Traces folder as the design writes it, under a made-up home,
    /// which Show in Finder never makes: previews write nowhere.
    static func settings(theme: Theme = .default, textSize: TextSize = .default, tab: SettingsTab = .default) -> SettingsViewModel {
        #if PERSONAL_BUILD
        let settings = SettingsViewModel(store: InMemorySettingsStore(), defaultTraceFolder: traceFolder, home: home, makeTraceFolder: { _ in })
        #else
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #endif
        settings.choose(theme)
        settings.choose(textSize)
        settings.show(tab)
        return settings
    }

    /// Settings on the Video tab with its choices as given, through their intents.
    static func videoSettings(
        scale: PictureScale = .default, shape: PictureShape = .default,
        smoothsPicture: Bool = false, showsFrameCounter: Bool = true
    ) -> SettingsViewModel {
        let settings = settings(theme: .default, textSize: .default, tab: .video)
        settings.choose(scale)
        settings.choose(shape)
        settings.smoothPicture(smoothsPicture)
        settings.showFrameCounter(showsFrameCounter)
        return settings
    }

    #if PERSONAL_BUILD
    /// The made-up home folder the previews' folders are written from, as "~". Nothing there is read.
    static let home = "/Users/you"
    /// The app's own Traces folder, as the design's Settings › Personal writes it, under the made-up home:
    /// no preview reads or writes it.
    static let traceFolder = URL(fileURLWithPath: home + "/Library/Application Support/local.istation.macos.personal/Traces", isDirectory: true)
    /// Another folder chosen through the file picker, under the made-up home.
    static let chosenTraceFolder = URL(fileURLWithPath: home + "/Documents/Traces", isDirectory: true)

    /// Settings on `tab` with the Personal tab's options as given, through their intents.
    static func settings(tab: SettingsTab, showsDebugDrawer: Bool, keepsBIOSPutchar: Bool) -> SettingsViewModel {
        let settings = settings(theme: .default, textSize: .default, tab: tab)
        settings.showDebugDrawer(showsDebugDrawer)
        settings.keepBIOSPutchar(keepsBIOSPutchar)
        return settings
    }

    /// Settings on `tab` with `traceFolder` chosen through the file picker's intent.
    static func settings(tab: SettingsTab, traceFolder: URL) -> SettingsViewModel {
        let settings = settings(theme: .default, textSize: .default, tab: tab)
        settings.useTraceFolder(traceFolder)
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
