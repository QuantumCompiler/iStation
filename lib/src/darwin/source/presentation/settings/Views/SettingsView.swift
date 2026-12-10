// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles
import SwiftUI

/// The Settings window's content: a tab per `SettingsViewModel.tabs`, each named with its symbol in the
/// window's toolbar, the last one shown opening again. In the macOS app's `Settings` scene the tabs are
/// the toolbar's and the window takes the shown tab's name as its title, as the design's
/// `Mac-SettingsVideo`, `Mac-SettingsAppearance` and `Mac-SettingsPersonal` draw it.
public struct SettingsView: View {
    private let viewModel: SettingsViewModel

    /// The window for `viewModel`.
    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        TabView(selection: tab) {
            ForEach(viewModel.tabs) { tab in
                content(of: tab)
                    .tabItem { Label(tab.name, systemImage: Self.symbol(of: tab)) }
                    .tag(tab)
            }
        }
    }

    @ViewBuilder
    private func content(of tab: SettingsTab) -> some View {
        switch tab {
        case .video:
            VideoSettingsView(viewModel: viewModel)
        case .appearance:
            AppearanceSettingsView(viewModel: viewModel)
        #if PERSONAL_BUILD
        case .personal:
            PersonalSettingsView(viewModel: viewModel)
        #endif
        }
    }

    /// The tab's symbol: the design's display for Video, palette for Appearance and person for Personal.
    static func symbol(of tab: SettingsTab) -> String {
        switch tab {
        case .video: Symbols.video
        case .appearance: Symbols.appearance
        #if PERSONAL_BUILD
        case .personal: Symbols.person
        #endif
        }
    }

    private var tab: Binding<SettingsTab> {
        Binding(get: { viewModel.tab }, set: { viewModel.show($0) })
    }
}

extension View {
    /// Draws the views below as Settings says: at its text size (`\.textSize`, which every text style
    /// reads on macOS), and in its theme's contrast (`ThemeApplication.Contrast`), so they draw again
    /// whenever the theme changes — Dark to High contrast included, which asks the system for no new
    /// appearance. The app applies it at the root of each of its windows; `Theme.applied` and the
    /// system's appearance are the app's to set (`ThemeApplication`), since they reach past SwiftUI.
    public func appliesSettings(_ settings: SettingsViewModel) -> some View {
        modifier(AppliedSettings(settings: settings))
    }
}

/// `appliesSettings(_:)`. The contrast is set to the system's own while the theme follows the system,
/// rather than left unset, so the views below keep their identity, and their state, across every change.
private struct AppliedSettings: ViewModifier {
    let settings: SettingsViewModel
    @Environment(\.colorSchemeContrast) private var systemContrast

    func body(content: Content) -> some View {
        content
            .environment(\.textSize, settings.textSize)
            .environment(\._colorSchemeContrast, contrast)
    }

    private var contrast: ColorSchemeContrast {
        switch ThemeApplication.Contrast(settings.theme) {
        case .system: systemContrast
        case .standard: .standard
        case .increased: .increased
        }
    }
}

#if DEBUG
#Preview("Settings") {
    let settings = PreviewSettings.settings()
    SettingsView(viewModel: settings)
        .previewed(with: settings)
}

#Preview("Settings, on the Video tab") {
    let settings = PreviewSettings.settings(tab: .video)
    SettingsView(viewModel: settings)
        .previewed(with: settings)
}

#if PERSONAL_BUILD
#Preview("Settings, on the Personal tab") {
    let settings = PreviewSettings.settings(tab: .personal)
    SettingsView(viewModel: settings)
        .previewed(with: settings)
}
#endif
#endif
