// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import AppKit
import PresentationSettings
import PresentationStyles

/// Applies the theme setting to the app, as `ThemeApplication` works it out (5a's contract, Milestone S):
/// `Theme.applied` first, which every palette color reads when it is drawn; then the app's appearance, so
/// AppKit's own controls, menus and fields draw dark or light to match; then every window's views marked
/// to draw again, for what AppKit draws with the palette itself. SwiftUI's views draw again through
/// `appliesSettings(_:)`, whose contrast changes with the theme. It applies the theme at launch, on every
/// change Settings tells it of, and whenever the system's Increase Contrast changes.
@MainActor
final class ThemeApplier {
    /// The theme last chosen.
    private var theme = Theme.default
    private var observers: [NSObjectProtocol] = []

    /// Sets `Theme.applied` to `theme` at once, before any window draws, and the rest now if the app has
    /// an `NSApp` to set already, else once it is about to finish launching; then follows Increase Contrast.
    func start(with theme: Theme) {
        self.theme = theme
        Theme.applied = theme
        if NSApp != nil {
            apply()
        }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.willFinishLaunchingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        })
        // Increase Contrast turns Match the system's high contrast on and off, and decides whether Dark
        // Aqua is asked for; the workspace posts its change on its own notification center.
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        })
    }

    /// Applies `theme`, the one Settings now holds.
    func apply(_ theme: Theme) {
        self.theme = theme
        apply()
    }

    private func apply() {
        let application = ThemeApplication(theme: theme, increaseContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
        Theme.applied = application.theme
        guard let app = NSApp else { return }
        app.appearance = switch application.appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        // Dark and High contrast both ask for Dark Aqua, so AppKit sees no change to redraw for.
        for window in app.windows {
            if let frame = window.contentView?.superview ?? window.contentView {
                Self.drawAgain(frame)
            }
            window.invalidateShadow()
        }
    }

    /// Marks `view` and every view inside it to draw again.
    private static func drawAgain(_ view: NSView) {
        view.needsDisplay = true
        for subview in view.subviews {
            drawAgain(subview)
        }
    }
}
