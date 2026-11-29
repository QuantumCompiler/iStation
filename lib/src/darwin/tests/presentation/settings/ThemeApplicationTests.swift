// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import PresentationSettings
import PresentationStyles
import SwiftUI
import Testing

/// What the apps set for each theme setting while Increase Contrast is off and on: `Theme.applied` to
/// the choice, and the system asked for dark, light or nothing — agreeing with `styles`' own answer for
/// each platform, so the app's calls can't drift from the palette's.
@Suite struct ThemeApplicationTests {
    static let expected: [(Theme, Bool, ThemeApplication.Appearance)] = [
        (.system, false, .system),
        (.system, true, .dark),
        (.dark, false, .dark),
        (.dark, true, .dark),
        (.light, false, .light),
        (.light, true, .light),
        (.highContrast, false, .dark),
        (.highContrast, true, .dark),
    ]

    @Test(arguments: expected)
    func eachChoiceAsksForItsAppearance(theme: Theme, increaseContrast: Bool, appearance: ThemeApplication.Appearance) {
        let application = ThemeApplication(theme: theme, increaseContrast: increaseContrast)
        #expect(application.theme == theme, "Theme.applied is always the choice itself")
        #expect(application.appearance == appearance)
    }

    @Test func everyChoiceAndContrastIsCovered() {
        let covered = Set(Self.expected.map { "\($0.0)-\($0.1)" })
        #expect(covered.count == Theme.allCases.count * 2)
    }

    @Test(arguments: Theme.allCases, [false, true])
    func itAgreesWithTheSchemeStylesAsksFor(theme: Theme, increaseContrast: Bool) {
        let appearance = ThemeApplication(theme: theme, increaseContrast: increaseContrast).appearance
        let scheme = theme.colorScheme(increaseContrast: increaseContrast)
        #expect(appearance == (scheme == nil ? .system : scheme == .dark ? .dark : .light))
        #if os(macOS)
        let name = theme.appearanceName(increaseContrast: increaseContrast)
        #expect(appearance == (name == nil ? .system : name == .darkAqua ? .dark : .light))
        #else
        let style = theme.userInterfaceStyle(increaseContrast: increaseContrast)
        #expect(appearance == (style == nil ? .system : style == .dark ? .dark : .light))
        #endif
    }

    @Test(arguments: Theme.allCases, [false, true])
    func whatIsDrawnIsDarkBasedWheneverDarkIsAskedFor(theme: Theme, increaseContrast: Bool) {
        let application = ThemeApplication(theme: theme, increaseContrast: increaseContrast)
        for systemIsDark in [false, true] {
            let drawn = theme.resolved(systemIsDark: systemIsDark, increaseContrast: increaseContrast)
            switch application.appearance {
            case .dark: #expect(drawn != .light)
            case .light: #expect(drawn == .light)
            case .system: #expect(drawn == (systemIsDark ? .dark : .light))
            }
        }
    }
}

/// The contrast each theme setting draws in, whatever Increase Contrast is: the system's while it
/// follows the system, else standard or increased — so a move between Dark and High contrast, which ask
/// for the same appearance, still changes what the views are drawn in.
@Suite struct ThemeContrastTests {
    @Test(arguments: [
        (Theme.system, ThemeApplication.Contrast.system), (.dark, .standard), (.light, .standard), (.highContrast, .increased),
    ])
    func eachChoiceDrawsInItsContrast(theme: Theme, contrast: ThemeApplication.Contrast) {
        for increaseContrast in [false, true] {
            #expect(ThemeApplication(theme: theme, increaseContrast: increaseContrast).contrast == contrast)
        }
        #expect(ThemeApplication.Contrast(theme) == contrast)
    }

    @Test func darkAndHighContrastAskForOneAppearanceButDrawInTwoContrasts() {
        for increaseContrast in [false, true] {
            let dark = ThemeApplication(theme: .dark, increaseContrast: increaseContrast)
            let contrast = ThemeApplication(theme: .highContrast, increaseContrast: increaseContrast)
            #expect(dark.appearance == contrast.appearance)
            #expect(dark.contrast != contrast.contrast)
        }
    }

    #if !os(macOS)
    @Test(arguments: Theme.allCases)
    func itAgreesWithTheContrastStylesOverridesOnIOS(theme: Theme) {
        let expected: ThemeApplication.Contrast = switch theme.accessibilityContrast {
        case nil: .system
        case .high?: .increased
        default: .standard
        }
        #expect(ThemeApplication.Contrast(theme) == expected)
    }
    #endif
}
