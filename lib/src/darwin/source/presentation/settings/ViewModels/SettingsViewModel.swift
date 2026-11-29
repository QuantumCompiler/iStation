// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Observation
import PresentationStyles

/// The Settings window, at the design's Today level: the theme and the text size on the Appearance tab,
/// and in personal builds the Personal tab's options, kept in the store it is given and remembered with
/// the last tab shown. Every setting has a default, and a stored value that is missing or that this
/// version doesn't know reads as it, so an older install keeps loading. The app reads `theme` and
/// `textSize` to restyle itself: it is told of each new theme through `onThemeChange`, and draws its
/// windows at `textSize` (`appliesSettings(_:)`).
@MainActor
@Observable
public final class SettingsViewModel {
    /// The theme the app draws in: Match the system unless the person chose another.
    public private(set) var theme: Theme
    /// The text size the macOS app draws at: Medium unless the person chose another.
    public private(set) var textSize: TextSize
    /// The tab the window shows, and opens on next time.
    public private(set) var tab: SettingsTab
    #if PERSONAL_BUILD
    /// Whether the player shows the debug drawer while a run plays (personal builds only; the drawer is
    /// 5f's). On unless the person turned it off, as the design has it.
    public private(set) var showsDebugDrawer: Bool
    /// Whether a run keeps what the BIOS prints through its putchar (personal builds only; the capture
    /// is 5f's). On unless the person turned it off, as the design has it.
    public private(set) var keepsBIOSPutchar: Bool
    #endif

    @ObservationIgnored private let store: any SettingsStore
    @ObservationIgnored private let onThemeChange: @MainActor (Theme) -> Void

    /// The settings kept in `store`, telling `onThemeChange` of each theme chosen that differs from the
    /// one before; the app applies it there (`ThemeApplication`).
    public init(store: any SettingsStore, onThemeChange: @escaping @MainActor (Theme) -> Void = { _ in }) {
        self.store = store
        self.onThemeChange = onThemeChange
        theme = store.string(forKey: Key.theme).flatMap(Theme.init(rawValue:)) ?? .default
        textSize = store.string(forKey: Key.textSize).flatMap(TextSize.init(rawValue:)) ?? .default
        tab = store.string(forKey: Key.tab).flatMap(SettingsTab.init(rawValue:)) ?? .default
        #if PERSONAL_BUILD
        showsDebugDrawer = store.bool(forKey: Key.debugDrawer) ?? true
        keepsBIOSPutchar = store.bool(forKey: Key.keepBIOSPutchar) ?? true
        #endif
    }

    // MARK: What the window lists

    /// The window's tabs, in order: this build's.
    public var tabs: [SettingsTab] { SettingsTab.allCases }
    /// The theme's choices, Match the system first.
    public var themes: [Theme] { Theme.allCases }
    /// The text size's choices, smallest first.
    public var textSizes: [TextSize] { TextSize.allCases }

    // MARK: Intents

    /// Chooses `theme`, keeps it, and tells the app when it changed.
    public func choose(_ theme: Theme) {
        store.set(theme.rawValue, forKey: Key.theme)
        guard theme != self.theme else { return }
        self.theme = theme
        onThemeChange(theme)
    }

    /// Chooses `textSize` and keeps it.
    public func choose(_ textSize: TextSize) {
        store.set(textSize.rawValue, forKey: Key.textSize)
        self.textSize = textSize
    }

    /// Shows `tab`, and remembers it for next time.
    public func show(_ tab: SettingsTab) {
        store.set(tab.rawValue, forKey: Key.tab)
        self.tab = tab
    }

    #if PERSONAL_BUILD
    /// Turns the debug drawer's option on or off, and keeps it.
    public func showDebugDrawer(_ shows: Bool) {
        store.set(shows, forKey: Key.debugDrawer)
        showsDebugDrawer = shows
    }

    /// Turns keeping the BIOS's putchar output on or off, and keeps it.
    public func keepBIOSPutchar(_ keeps: Bool) {
        store.set(keeps, forKey: Key.keepBIOSPutchar)
        keepsBIOSPutchar = keeps
    }
    #endif

    // MARK: Keys

    /// The keys each setting is kept under; `UserDefaultsSettingsStore` prefixes them with the app's name.
    enum Key {
        /// The theme: `Theme`'s raw value.
        static let theme = "theme"
        /// The text size: `TextSize`'s raw value.
        static let textSize = "textSize"
        /// The last tab shown: `SettingsTab`'s raw value.
        static let tab = "settingsTab"
        #if PERSONAL_BUILD
        /// The debug drawer's option, a flag.
        static let debugDrawer = "debugDrawer"
        /// Keeping the BIOS's putchar output, a flag.
        static let keepBIOSPutchar = "keepBIOSPutchar"
        #endif
    }
}
