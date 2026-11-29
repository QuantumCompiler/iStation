// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import Foundation
@testable import PresentationSettings
import SupportSandbox
import Testing

/// Settings › Personal's trace folder (5f), personal builds only: the app's own Traces folder by default,
/// another chosen through the file picker and kept by its bookmark — in a store held in memory, and in
/// the app's `UserDefaults` store over a suite inside a `Sandbox` — handed on to the recorder as it is
/// chosen, and a kept value that leads nowhere read as the default. Every folder is inside a `Sandbox`.
@MainActor
@Suite struct TraceFolderTests {
    /// Settings over `store` whose own Traces folder is `traces`, under `home`, made by the file system as
    /// the app makes it, telling `changes` of each folder chosen.
    func settings(_ store: any SettingsStore, traces: URL, home: URL, changes: Changes = Changes()) -> SettingsViewModel {
        SettingsViewModel(store: store, defaultTraceFolder: traces, home: home.path, makeTraceFolder: { folder in
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }) { _ in } onTraceFolderChange: { changes.folders.append($0) }
    }

    @Test func theAppsOwnTracesFolderIsTheDefault() throws {
        let sandbox = try Sandbox()
        let home = try sandbox.makeFolder("home")
        let traces = home.appendingPathComponent("Library/Application Support/local.istation.macos.personal/Traces", isDirectory: true)
        let store = InMemorySettingsStore()
        let settings = settings(store, traces: traces, home: home)
        #expect(settings.traceFolder == traces)
        #expect(settings.traceFolderShown == "~/Library/Application Support/local.istation.macos.personal/Traces")
        #expect(store.strings["traceFolder"] == nil, "the default isn't kept: it is the app's to hand in")
        #expect(!settings.isChoosingTraceFolder)
    }

    @Test func settingsWithoutAFolderOfTheAppsHaveNone() {
        // The iOS app's, whose personal build has no Tools pane.
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #expect(settings.traceFolder == nil)
        #expect(settings.traceFolderShown == "")
        #expect(settings.traceFolderToShow() == nil)
    }

    @Test func chooseOpensThePickerAndAFolderChosenIsKeptByItsBookmarkAndHandedOn() throws {
        let sandbox = try Sandbox()
        let home = try sandbox.makeFolder("home")
        let traces = home.appendingPathComponent("Traces", isDirectory: true)
        let chosen = try sandbox.makeFolder("home/Documents/My Traces")
        let store = InMemorySettingsStore()
        let changes = Changes()
        let settings = settings(store, traces: traces, home: home, changes: changes)
        settings.chooseTraceFolder()
        #expect(settings.isChoosingTraceFolder)
        settings.useTraceFolder(chosen)
        #expect(!settings.isChoosingTraceFolder)
        #expect(settings.traceFolder == chosen)
        #expect(settings.traceFolderShown == "~/Documents/My Traces")
        #expect(changes.folders == [chosen], "the recorder is told")
        let kept = try #require(store.strings["traceFolder"])
        #expect(Data(base64Encoded: kept) != nil, "its bookmark, as base64")
        // A later launch reads it back through the bookmark.
        let again = self.settings(store, traces: traces, home: home)
        #expect(again.traceFolder?.resolvingSymlinksInPath().path == chosen.resolvingSymlinksInPath().path)
    }

    @Test func aChosenFolderThatMovedIsFoundByItsBookmark() throws {
        let sandbox = try Sandbox()
        let home = try sandbox.makeFolder("home")
        let chosen = try sandbox.makeFolder("home/Traces A")
        let store = InMemorySettingsStore()
        settings(store, traces: home.appendingPathComponent("Traces"), home: home).useTraceFolder(chosen)
        let moved = home.appendingPathComponent("Traces B", isDirectory: true)
        try FileManager.default.moveItem(at: chosen, to: moved)
        let again = settings(store, traces: home.appendingPathComponent("Traces"), home: home)
        #expect(again.traceFolder?.standardizedFileURL.resolvingSymlinksInPath().path == moved.standardizedFileURL.resolvingSymlinksInPath().path)
    }

    @Test func aKeptValueThatLeadsNowhereReadsAsTheDefault() throws {
        let sandbox = try Sandbox()
        let home = try sandbox.makeFolder("home")
        let traces = home.appendingPathComponent("Traces", isDirectory: true)
        // Not base64, base64 of no bookmark, and a bookmark to a folder since deleted.
        let gone = try sandbox.makeFolder("home/Gone")
        let bookmark = try gone.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        try FileManager.default.removeItem(at: gone)
        for kept in ["not a bookmark", Data("not a bookmark".utf8).base64EncodedString(), bookmark.base64EncodedString()] {
            let settings = settings(InMemorySettingsStore(strings: ["traceFolder": kept]), traces: traces, home: home)
            #expect(settings.traceFolder == traces, "\(kept.prefix(24)) reads as the app's own folder")
        }
    }

    @Test func showInFinderMakesTheFolderFirst() throws {
        let sandbox = try Sandbox()
        let home = try sandbox.makeFolder("home")
        let traces = home.appendingPathComponent("Library/Application Support/local.istation.macos.personal/Traces", isDirectory: true)
        let settings = settings(InMemorySettingsStore(), traces: traces, home: home)
        #expect(!FileManager.default.fileExists(atPath: traces.path))
        #expect(settings.traceFolderToShow() == traces)
        var isFolder: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: traces.path, isDirectory: &isFolder) && isFolder.boolValue)
        #expect(settings.traceFolderToShow() == traces, "and again once it is there")
    }

    @Test func aPreviewsShowInFinderWritesNowhere() {
        // The previews' folder is made up, under a made-up home: Show in Finder hands it on as it is,
        // and nothing is made there (ADR 0021: previews write nowhere).
        let settings = PreviewSettings.settings(tab: .personal)
        #expect(settings.traceFolderToShow() == PreviewSettings.traceFolder)
        #expect(!FileManager.default.fileExists(atPath: PreviewSettings.traceFolder.path))
        let chosen = PreviewSettings.settings(tab: .personal, traceFolder: PreviewSettings.chosenTraceFolder)
        #expect(chosen.traceFolderToShow() == PreviewSettings.chosenTraceFolder)
        #expect(!FileManager.default.fileExists(atPath: PreviewSettings.chosenTraceFolder.path))
    }

    @Test func aFolderThatCantBeMadeShowsNothing() throws {
        let sandbox = try Sandbox()
        let file = try sandbox.write("a file, not a folder", to: "home/Traces")
        let settings = settings(InMemorySettingsStore(), traces: file, home: sandbox.url("home"))
        #expect(settings.traceFolderToShow() == nil)
    }

    @Test func theAppsStoreKeepsTheChosenFolder() throws {
        let sandbox = try Sandbox()
        let home = try sandbox.makeFolder("home")
        let chosen = try sandbox.makeFolder("home/Chosen")
        let name = sandbox.url("settings").path
        let defaults = try #require(UserDefaults(suiteName: name))
        settings(UserDefaultsSettingsStore(defaults: defaults), traces: home.appendingPathComponent("Traces"), home: home).useTraceFolder(chosen)
        #expect(defaults.string(forKey: "iStation.traceFolder") != nil)
        let again = settings(UserDefaultsSettingsStore(defaults: try #require(UserDefaults(suiteName: name))), traces: home.appendingPathComponent("Traces"), home: home)
        #expect(again.traceFolder?.resolvingSymlinksInPath().path == chosen.resolvingSymlinksInPath().path)
    }
}

/// The folders Settings handed on, in order.
@MainActor
final class Changes {
    var folders: [URL] = []
}
#endif
