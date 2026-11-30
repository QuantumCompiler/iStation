// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import PresentationStyles
@testable import PresentationSettings
import Testing

/// Settings' words are the design's own: every one the window shows is in the prototype
/// (`html/main.html`) as it is written, read here by its repository path, read-only.
@MainActor
@Suite struct SettingsTextTests {
    /// html/main.html, located from this file (lib/src/darwin/tests/presentation/settings/SettingsTextTests.swift).
    static let prototype = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("documentation/design/darwin/html/main.html")

    @Test func everyWordIsTheDesignsOwn() throws {
        let design = try String(contentsOf: Self.prototype, encoding: .utf8)
        var words = [
            "['appearance', '\(SettingsText.appearance)', 'palette']",
            "<span>\(SettingsText.theme)</span>", "<span>\(SettingsText.textSize)</span>",
            "<span>\(SettingsText.motion)</span>", SettingsText.motionFollowsTheSystem, "<span>\(SettingsText.preview)</span>",
            ">\(SettingsText.previewState)</span>", ">\(SettingsText.previewName)</span>", ">\(SettingsText.previewSerial)</span>",
            ">\(SettingsText.play)</button>",
        ] + TextSize.allCases.map { "opt('\($0.name)', s.textSize === '\($0.token)'" }
        // The Video tab (5g): its name and symbol, its rows and its choices, in the design's controls.
        words += [
            "['video', '\(SettingsText.video)', 'display']",
            "<span>\(SettingsText.scale)</span>", "<span>\(SettingsText.shape)</span>",
            ">\(SettingsText.smoothPicture)</label>", ">\(SettingsText.showFrameCounter)</label>",
            "<span>\(SettingsText.renderer)</span>", #"<span class="muted" data-contract="C24">\#(SettingsText.software)</span>"#,
            "opt('\(PictureScale.fit.name)', s.prefs.scale === 'fit'", "opt('\(PictureScale.wholeMultiples.name)', s.prefs.scale === 'integer'",
            "opt('\(PictureShape.television.name)', s.prefs.aspect === '4:3'", "opt('\(PictureShape.squarePixels.name)', s.prefs.aspect === 'square'",
        ]
        // The theme's choices are 5a's names, every one of them in the design's control.
        words += Theme.allCases.map { "opt('\($0.name)', s.themeChoice === " }
        #if PERSONAL_BUILD
        words += [
            "['personal', '\(SettingsText.personal)', 'person']",
            ">\(SettingsText.showDebugDrawer)</label>", ">\(SettingsText.keepBIOSPutchar)</label>",
            ">\(SettingsText.personalOnly)</span>",
            // The trace folder's row (5f): the app's own folder, then Show in Finder and Choose….
            "<span>\(SettingsText.traceFolder)</span>",
            #"<span class="mono cap">~/Library/Application Support/local.istation.macos.personal/Traces</span>"#,
            #"<button class="btn" onClick="{{ act.finder }}">\#(SettingsText.showInFinder)</button><button class="btn" onClick="{{ act.toastChooseFolder }}">\#(SettingsText.choose)</button>"#,
        ]
        #endif
        for word in words {
            #expect(design.contains(word), "html/main.html doesn't say \(word)")
        }
    }

    @Test func theVideoOptionsDefaultAsTheDesignHasThem() throws {
        let design = try String(contentsOf: Self.prototype, encoding: .utf8)
        #expect(design.contains("prefs: { scale: 'fit', aspect: '4:3', smoothing: false, hudFrames: true,"))
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #expect(settings.pictureScale == .fit && settings.pictureShape == .television)
        #expect(!settings.smoothsPicture && settings.showsFrameCounter)
    }

    @Test func thePersonalOptionsDefaultAsTheDesignHasThem() throws {
        let design = try String(contentsOf: Self.prototype, encoding: .utf8)
        #expect(design.contains("debugDrawer: true, keepTTY: true"))
        #if PERSONAL_BUILD
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #expect(settings.showsDebugDrawer && settings.keepsBIOSPutchar)
        #endif
    }
}
