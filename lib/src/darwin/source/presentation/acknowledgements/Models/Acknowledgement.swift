// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation

/// One component whose notice the apps carry: its name, licence, notice text and source.
public struct Acknowledgement: Identifiable, Equatable, Sendable {
    /// The entry itself, by its name.
    public var id: String { name }
    /// The component's name: "iStation", "ProjectPSX".
    public let name: String
    /// An SPDX licence identifier, e.g. "MIT".
    public let licence: String
    /// The notice its licence asks the apps to carry, as the acknowledgements list writes it.
    public let notice: String
    /// Where its source is published.
    public let source: URL

    /// An entry as the acknowledgements list gives it.
    public init(name: String, licence: String, notice: String, source: URL) {
        self.name = name
        self.licence = licence
        self.notice = notice
        self.source = source
    }

    /// The notice's copyright line, as the design's Acknowledgements window shows it under the name: the
    /// notice's first line that starts with "Copyright", or nil for a notice without one.
    public var copyright: String? {
        notice.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.hasPrefix("Copyright") }
    }

    /// The entries of an acknowledgements list (`lib/src/darwin/apps/Acknowledgements.json`) that one
    /// app carries, in the list's order. `app` is "macOS" or "iOS".
    public static func list(from data: Data, for app: String) throws -> [Acknowledgement] {
        try JSONDecoder().decode([Entry].self, from: data)
            .filter { $0.apps.contains(app) }
            .map { Acknowledgement(name: $0.name, licence: $0.licence, notice: $0.notice, source: $0.source) }
    }

    /// The list bundled with the running app, or no entries when it is missing or unreadable.
    public static func bundled(for app: String, in bundle: Bundle = .main) -> [Acknowledgement] {
        guard let url = bundle.url(forResource: "Acknowledgements", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? list(from: data, for: app)
        else { return [] }
        return entries
    }

    private struct Entry: Decodable {
        let name: String
        let licence: String
        let source: URL
        let apps: [String]
        let notice: String
    }
}
