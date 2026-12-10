// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if DEBUG
import Foundation
import PresentationStyles
@testable import PresentationSettings
import SwiftUI
import Testing

/// Settings' previews draw in the theme they choose, as the boards do: each asks for its theme's color
/// scheme, never by setting the app-wide `Theme.applied`, and every one goes through that helper, read
/// from the module's source by its repository path.
@MainActor
@Suite struct PreviewSettingsTests {
    /// The settings module's folder, located from this file (lib/src/darwin/tests/presentation/settings/PreviewSettingsTests.swift).
    static let module = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("sour" + "ce/presentation/settings")

    @Test func eachPreviewDrawsInTheSchemeItsThemeAsksFor() {
        let expected: [Theme: ColorScheme?] = [.system: nil, .dark: .dark, .light: .light, .highContrast: .dark]
        for theme in Theme.allCases {
            #expect(PreviewSettings.colorScheme(of: PreviewSettings.settings(theme: theme)) == expected[theme] ?? nil, "\(theme)")
        }
    }

    @Test func everyPreviewGoesThroughTheHelper() throws {
        let files = FileManager.default.enumerator(at: Self.module, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        var previews = 0
        for url in files {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard let previewed = text.components(separatedBy: "#Preview(").dropFirst().joined(separator: "#Preview(").nilIfEmpty else { continue }
            let count = text.components(separatedBy: "#Preview(").count - 1
            previews += count
            #expect(previewed.components(separatedBy: ".previewed(with: settings)").count - 1 == count,
                    "\(url.lastPathComponent): each Settings preview draws through .previewed(with:), in its theme's scheme")
            #expect(!previewed.contains(".appliesSettings("), "\(url.lastPathComponent): a preview applies its settings with .previewed(with:)")
        }
        #expect(previews >= 4)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
#endif
