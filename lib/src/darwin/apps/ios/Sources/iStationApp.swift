// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessSession
import PresentationAcknowledgements
import PresentationPlayer
import PresentationSettings
import PresentationStyles
import SwiftUI
import UIKit

/// The iOS app: the player, with the acknowledgements one tap away, drawn in the theme Settings keeps
/// (its Settings screen is 5n's). The composition root: it builds the console session, the settings and
/// the view-models, and holds no logic.
@main
struct iStationApp: App {
    @State private var player = PlayerViewModel(session: ConsoleSession())
    @State private var acknowledgements = AcknowledgementsViewModel(entries: Acknowledgement.bundled(for: "iOS"))
    /// The settings, kept in the app's own defaults: the theme the app draws in.
    @State private var settings: SettingsViewModel

    init() {
        let settings = SettingsViewModel(store: UserDefaultsSettingsStore(defaults: .standard)) { theme in
            ThemeApplier.apply(theme)
        }
        // Before anything draws; the windows take theirs once they exist.
        Theme.applied = settings.theme
        _settings = State(initialValue: settings)
    }

    var body: some Scene {
        WindowGroup {
            RootView(player: player, acknowledgements: acknowledgements)
                .appliesSettings(settings)
                .onAppear { ThemeApplier.apply(settings.theme) }
                .task {
                    // Increase Contrast turns Match the system's high contrast on and off.
                    for await _ in NotificationCenter.default.notifications(named: UIAccessibility.darkerSystemColorsStatusDidChangeNotification) {
                        ThemeApplier.apply(settings.theme)
                    }
                }
        }
    }
}

/// Applies the theme setting to the app's windows, as `ThemeApplication` works it out (5a's contract,
/// Milestone S): `Theme.applied`, which every palette color reads when it is drawn, then each window's
/// interface style and contrast, so UIKit's own controls match and every view draws again.
@MainActor
enum ThemeApplier {
    /// Applies `theme` to every window the app has.
    static func apply(_ theme: Theme) {
        let application = ThemeApplication(theme: theme, increaseContrast: UIAccessibility.isDarkerSystemColorsEnabled)
        Theme.applied = application.theme
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        for window in windows {
            window.overrideUserInterfaceStyle = switch application.appearance {
            case .system: .unspecified
            case .light: .light
            case .dark: .dark
            }
            switch application.contrast {
            case .system: window.traitOverrides.remove(UITraitAccessibilityContrast.self)
            case .standard: window.traitOverrides.accessibilityContrast = .normal
            case .increased: window.traitOverrides.accessibilityContrast = .high
            }
            window.setNeedsDisplay()
        }
    }
}

/// The one screen: the player, a toolbar button for the acknowledgements, and the routine's name.
struct RootView: View {
    let player: PlayerViewModel
    let acknowledgements: AcknowledgementsViewModel
    @State private var showsAcknowledgements = false

    var body: some View {
        NavigationStack {
            PlayerView(viewModel: player)
                .navigationTitle(Self.title)
                .toolbar {
                    Button { showsAcknowledgements = true } label: {
                        Label(AcknowledgementsText.title, systemImage: Symbols.acknowledgements)
                    }
                }
                .sheet(isPresented: $showsAcknowledgements) {
                    AcknowledgementsView(viewModel: acknowledgements)
                }
        }
    }

    /// The title says which routine built the app.
    static var title: String {
        #if PERSONAL_BUILD
        "iStation — Personal build"
        #else
        "iStation"
        #endif
    }
}
