// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation

/// Where Settings keeps its values, each a string or a flag under a key `SettingsViewModel` names. The
/// apps hand in `UserDefaultsSettingsStore` over their own standard defaults; previews and tests hand in
/// `InMemorySettingsStore`, so none of them reads or writes the person's settings. A store only keeps
/// what it is given: what a missing or unknown value means is the view-model's, which reads it as the
/// setting's default, so an older install's settings keep loading.
public protocol SettingsStore {
    /// The string kept under `key`; nil for none, or for a value that isn't a string.
    func string(forKey key: String) -> String?

    /// Keeps `value` under `key`, in place of what was there.
    func set(_ value: String, forKey key: String)

    /// The flag kept under `key`; nil for none, or for a value that isn't a flag.
    func bool(forKey key: String) -> Bool?

    /// Keeps `value` under `key`, in place of what was there.
    func set(_ value: Bool, forKey key: String)
}

/// Settings kept in a `UserDefaults` domain — the app's standard one, which each app and each build
/// routine has to itself — each key prefixed with the app's name (`iStation.theme`), so none can meet
/// a key the system or SwiftUI keeps there. A test hands in a suite named by a path inside its sandbox.
public final class UserDefaultsSettingsStore: SettingsStore {
    /// What every key is prefixed with in the domain.
    public static let keyPrefix = "iStation."

    /// The domain the values are kept in.
    private let defaults: UserDefaults

    /// A store over `defaults`: the app passes `.standard`.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The string under the prefixed `key`, never a number written as one.
    public func string(forKey key: String) -> String? {
        defaults.object(forKey: Self.keyPrefix + key) as? String
    }

    /// Keeps `value` under the prefixed `key`.
    public func set(_ value: String, forKey key: String) {
        defaults.set(value, forKey: Self.keyPrefix + key)
    }

    /// The flag under the prefixed `key`: a stored true or false, never a string or another number.
    public func bool(forKey key: String) -> Bool? {
        guard let number = defaults.object(forKey: Self.keyPrefix + key) as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    /// Keeps `value` under the prefixed `key`.
    public func set(_ value: Bool, forKey key: String) {
        defaults.set(value, forKey: Self.keyPrefix + key)
    }
}

/// Settings kept in memory, for previews and tests: it starts with the values it is given — any string,
/// so a test can store one this version doesn't know — and writes nothing anywhere.
public final class InMemorySettingsStore: SettingsStore {
    /// The strings kept, by key.
    public private(set) var strings: [String: String]
    /// The flags kept, by key.
    public private(set) var bools: [String: Bool]

    /// A store holding `strings` and `bools`; empty, every setting reads as its default.
    public init(strings: [String: String] = [:], bools: [String: Bool] = [:]) {
        self.strings = strings
        self.bools = bools
    }

    /// The string under `key`.
    public func string(forKey key: String) -> String? {
        strings[key]
    }

    /// Keeps `value` under `key`.
    public func set(_ value: String, forKey key: String) {
        strings[key] = value
    }

    /// The flag under `key`.
    public func bool(forKey key: String) -> Bool? {
        bools[key]
    }

    /// Keeps `value` under `key`.
    public func set(_ value: Bool, forKey key: String) {
        bools[key] = value
    }
}
