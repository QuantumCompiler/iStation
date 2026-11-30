// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles
@testable import PresentationSettings
import Testing

/// Settings over a store held in memory: every setting's default, each kept through the store and read
/// back by a new view-model, an unknown or missing stored value read as the default, the last tab
/// remembered, and the Personal tab in personal builds only.
@MainActor
@Suite struct SettingsViewModelTests {
    // MARK: Defaults

    @Test func anEmptyStoreReadsAsEveryDefault() {
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #expect(settings.theme == .system)
        #expect(settings.textSize == .medium)
        #expect(settings.tab == .video, "the first tab, as the design opens on its first")
        #if PERSONAL_BUILD
        #expect(settings.showsDebugDrawer)
        #expect(settings.keepsBIOSPutchar)
        #endif
    }

    @Test func theChoicesAreListedInTheDesignsOrder() {
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #expect(settings.themes.map(\.name) == ["Match the system", "Dark", "Light", "High contrast"])
        #expect(settings.textSizes.map(\.name) == ["Small", "Medium", "Large", "Extra large"])
    }

    // MARK: Persistence

    @Test(arguments: Theme.allCases)
    func aThemeIsKeptAndReadBack(theme: Theme) {
        let store = InMemorySettingsStore()
        SettingsViewModel(store: store).choose(theme)
        #expect(store.strings[SettingsViewModel.Key.theme] == theme.rawValue)
        #expect(SettingsViewModel(store: store).theme == theme)
    }

    @Test(arguments: TextSize.allCases)
    func aTextSizeIsKeptAndReadBack(size: TextSize) {
        let store = InMemorySettingsStore()
        let settings = SettingsViewModel(store: store)
        settings.choose(size)
        #expect(settings.textSize == size)
        #expect(store.strings[SettingsViewModel.Key.textSize] == size.rawValue)
        #expect(SettingsViewModel(store: store).textSize == size)
    }

    @Test func theStoredValuesAreTheSettingsOwnNames() {
        let store = InMemorySettingsStore()
        let settings = SettingsViewModel(store: store)
        settings.choose(Theme.highContrast)
        settings.choose(TextSize.extraLarge)
        settings.show(.appearance)
        #expect(store.strings == ["theme": "highContrast", "textSize": "extraLarge", "settingsTab": "appearance"])
        #expect(store.bools.isEmpty)
    }

    @Test func eachThemeChangeIsToldOnceAndAnUnchangedOneNever() {
        var told: [Theme] = []
        let settings = SettingsViewModel(store: InMemorySettingsStore(strings: ["theme": "dark"])) { told.append($0) }
        settings.choose(Theme.dark)
        settings.choose(Theme.highContrast)
        settings.choose(Theme.highContrast)
        settings.choose(Theme.system)
        #expect(told == [.highContrast, .system])
        #expect(settings.theme == .system)
    }

    // MARK: Unknown values

    @Test func anUnknownStoredValueReadsAsTheDefault() {
        let store = InMemorySettingsStore(strings: ["theme": "sepia", "textSize": "huge", "settingsTab": "controllers"])
        let settings = SettingsViewModel(store: store)
        #expect(settings.theme == .default)
        #expect(settings.textSize == .default)
        #expect(settings.tab == .default)
    }

    @Test func choosingOverAnUnknownValueKeepsTheChoice() {
        let store = InMemorySettingsStore(strings: ["theme": "sepia"])
        SettingsViewModel(store: store).choose(Theme.default)
        #expect(store.strings["theme"] == "system")
    }

    // MARK: The last tab

    @Test func theLastTabIsRemembered() {
        let store = InMemorySettingsStore()
        let settings = SettingsViewModel(store: store)
        for tab in settings.tabs {
            settings.show(tab)
            #expect(settings.tab == tab)
            #expect(SettingsViewModel(store: store).tab == tab, "a new window opens on \(tab)")
        }
        #expect(store.strings["settingsTab"] == settings.tabs.last?.rawValue)
    }

    @Test func eachTabIsNamedAsTheDesignNamesIt() {
        #expect(SettingsTab.video.name == "Video")
        #expect(SettingsView.symbol(of: .video) == Symbols.video)
        #expect(SettingsTab.appearance.name == "Appearance")
        #expect(SettingsView.symbol(of: .appearance) == Symbols.appearance)
        #if PERSONAL_BUILD
        #expect(SettingsTab.personal.name == "Personal")
        #expect(SettingsView.symbol(of: .personal) == Symbols.person)
        #endif
    }

    // MARK: The Personal tab

    @Test func thePersonalTabIsOnlyInPersonalBuilds() {
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #if PERSONAL_BUILD
        #expect(settings.tabs == [.video, .appearance, .personal])
        #else
        #expect(settings.tabs == [.video, .appearance])
        #endif
        #expect(settings.tabs.first == .video, "as the design orders them, Video before Appearance")
    }

    @Test func aRememberedPersonalTabOpensOnlyInAPersonalBuild() {
        let settings = SettingsViewModel(store: InMemorySettingsStore(strings: ["settingsTab": "personal"]))
        #if PERSONAL_BUILD
        #expect(settings.tab == .personal)
        #else
        #expect(settings.tab == .video, "an App Store build reads a remembered Personal tab as the first, Video")
        #endif
    }

    #if PERSONAL_BUILD
    @Test func thePersonalOptionsAreKeptAndReadBack() {
        let store = InMemorySettingsStore()
        let settings = SettingsViewModel(store: store)
        settings.showDebugDrawer(false)
        settings.keepBIOSPutchar(false)
        #expect(!settings.showsDebugDrawer && !settings.keepsBIOSPutchar)
        #expect(store.bools == ["debugDrawer": false, "keepBIOSPutchar": false])
        let again = SettingsViewModel(store: store)
        #expect(!again.showsDebugDrawer && !again.keepsBIOSPutchar)
        again.showDebugDrawer(true)
        #expect(SettingsViewModel(store: store).showsDebugDrawer)
        #expect(!SettingsViewModel(store: store).keepsBIOSPutchar)
    }
    #endif
}
