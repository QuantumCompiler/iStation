// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import PresentationStyles
@testable import PresentationSettings
import SupportSandbox
import Testing

/// The app's store over `UserDefaults`, in a suite made for each test inside a `Sandbox` — never the
/// standard domain, so no test reads or writes the person's settings. A suite named by an absolute path
/// is kept in a property list at that path; one named otherwise is kept in the home folder's
/// Preferences, and removing its domain leaves its emptied file there (measured 2026-11-23).
@MainActor
@Suite struct UserDefaultsSettingsStoreTests {
    /// A defaults suite of its own, in a property list inside a sandbox removed when `body` ends; `body`
    /// is given the suite's name, so it can open the suite again as a later launch would.
    private func withSuite(_ body: (UserDefaults, String) throws -> Void) throws {
        let sandbox = try Sandbox()
        let name = sandbox.url("settings").path
        #expect(name.hasPrefix("/"), "an absolute path keeps the suite inside the sandbox")
        let defaults = try #require(UserDefaults(suiteName: name))
        try body(defaults, name)
    }

    @Test func everyKeyIsPrefixedWithTheAppsName() throws {
        try withSuite { defaults, _ in
            let store = UserDefaultsSettingsStore(defaults: defaults)
            store.set("dark", forKey: "theme")
            store.set(false, forKey: "debugDrawer")
            #expect(defaults.string(forKey: "iStation.theme") == "dark")
            #expect(defaults.object(forKey: "iStation.debugDrawer") as? Bool == false)
            #expect(defaults.object(forKey: "theme") == nil)
        }
    }

    @Test func aSettingIsKeptAndReadBackByAnotherStore() throws {
        try withSuite { defaults, name in
            let settings = SettingsViewModel(store: UserDefaultsSettingsStore(defaults: defaults))
            settings.choose(Theme.light)
            settings.choose(TextSize.small)
            let again = SettingsViewModel(store: UserDefaultsSettingsStore(defaults: try #require(UserDefaults(suiteName: name))))
            #expect(again.theme == .light)
            #expect(again.textSize == .small)
        }
    }

    @Test func aMissingValueIsNil() throws {
        try withSuite { defaults, _ in
            let store = UserDefaultsSettingsStore(defaults: defaults)
            #expect(store.string(forKey: "theme") == nil)
            #expect(store.bool(forKey: "debugDrawer") == nil)
        }
    }

    @Test func aValueOfAnotherKindIsNilSoItReadsAsTheDefault() throws {
        try withSuite { defaults, _ in
            defaults.set(3, forKey: "iStation.theme")
            defaults.set("yes", forKey: "iStation.debugDrawer")
            defaults.set(2, forKey: "iStation.keepBIOSPutchar")
            let store = UserDefaultsSettingsStore(defaults: defaults)
            #expect(store.string(forKey: "theme") == nil, "a number is not a stored theme")
            #expect(store.bool(forKey: "debugDrawer") == nil, "a string is not a stored flag")
            #expect(store.bool(forKey: "keepBIOSPutchar") == nil, "nor is a number")
            #expect(SettingsViewModel(store: store).theme == .default)
        }
    }

    @Test func anUnknownValueReadsAsTheDefault() throws {
        try withSuite { defaults, _ in
            defaults.set("sepia", forKey: "iStation.theme")
            defaults.set("tiny", forKey: "iStation.textSize")
            let settings = SettingsViewModel(store: UserDefaultsSettingsStore(defaults: defaults))
            #expect(settings.theme == .default)
            #expect(settings.textSize == .default)
        }
    }

    #if PERSONAL_BUILD
    @Test func aFlagIsKeptAndReadBack() throws {
        try withSuite { defaults, _ in
            let settings = SettingsViewModel(store: UserDefaultsSettingsStore(defaults: defaults))
            settings.keepBIOSPutchar(false)
            #expect(SettingsViewModel(store: UserDefaultsSettingsStore(defaults: defaults)).keepsBIOSPutchar == false)
            #expect(SettingsViewModel(store: UserDefaultsSettingsStore(defaults: defaults)).showsDebugDrawer)
        }
    }
    #endif
}

/// The in-memory store keeps exactly what it is given.
@Suite struct InMemorySettingsStoreTests {
    @Test func itKeepsWhatItIsGivenAndNothingElse() {
        let store = InMemorySettingsStore(strings: ["theme": "sepia"])
        #expect(store.string(forKey: "theme") == "sepia")
        #expect(store.bool(forKey: "theme") == nil)
        store.set(true, forKey: "debugDrawer")
        store.set("dark", forKey: "theme")
        #expect(store.strings == ["theme": "dark"])
        #expect(store.bools == ["debugDrawer": true])
    }
}
