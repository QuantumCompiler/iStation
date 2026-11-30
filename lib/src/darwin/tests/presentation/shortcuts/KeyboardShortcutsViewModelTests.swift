// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import PresentationShortcuts
import PresentationStyles
import Testing

/// The Keyboard Shortcuts sheet lists the shortcuts a build has, from the list the menus bind, in the
/// design's groups and order, and opens only over nothing else.
@MainActor
@Suite struct KeyboardShortcutsViewModelTests {
    /// Each group's labels, as a sheet lists them.
    func labels(_ sheet: KeyboardShortcutsViewModel) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: sheet.sections.map { ($0.title, $0.shortcuts.map(\.label)) })
    }

    @Test func itListsThisBuildsShortcutsInTheDesignsGroupsAndOrder() {
        let sheet = KeyboardShortcutsViewModel()
        #expect(sheet.sections.flatMap(\.shortcuts) == Shortcut.listed())
        let listedGroups = Set(Shortcut.listed().map(\.group))
        let groups = Shortcut.Group.allCases.filter { listedGroups.contains($0) }
        #expect(sheet.sections.map(\.group) == groups)
        let available = sheet.sections.flatMap(\.shortcuts).allSatisfy(\.isAvailable)
        #expect(available)
    }

    @Test(arguments: [false, true])
    func todayItListsTheKeysWhoseFeaturesExist(personalBuild: Bool) {
        // The builds differ by the personal build's own three, which 5f turned on: Tools, the debug drawer
        // and recording a trace.
        let sheet = KeyboardShortcutsViewModel(shortcuts: Shortcut.listed(inPersonalBuild: personalBuild))
        #expect(sheet.sections.map(\.title) == ["Library", "Playing", "Windows", "Jobs and tools"])
        let personal = { (label: String) in personalBuild ? [label] : [] }
        #expect(labels(sheet) == [
            "Library": [
                "Add Games…", "Add Folder…", "Search", "All Games", "Recently Played", "BIOS",
            ] + personal("Tools (personal build)") + [
                "Show or hide the sidebar", "Show or hide game info", "Play the selected game", "Move the selection",
                "Remove from Library…",
            ],
            "Playing": ["Pause or resume", "Reset…", "Save Screenshot", "Full screen"] + personal("Debug drawer (personal build)") + ["Stop playing…"],
            "Windows": ["Settings", "Acknowledgements", "Keyboard Shortcuts", "Close a window, sheet or alert"],
            "Jobs and tools": ["Stop the running job"] + personal("Record a trace (personal build)"),
        ])
    }

    @Test func aPersonalBuildsOwnShortcutIsListedOnlyInAPersonalBuild() {
        let drawer = Shortcut(
            "drawer", .playing, "Debug drawer (personal build)", .character("d"), [.option, .command], .menuItem(.tools),
            item: "5f", isOn: true, isPersonal: true
        )
        #expect(drawer.isAvailable(inPersonalBuild: true))
        #expect(!drawer.isAvailable(inPersonalBuild: false))
        let later = Shortcut("later", .playing, "Later", .character("l"), .command, .menuItem(.game), item: "5l", isOn: false)
        #expect(!later.isAvailable(inPersonalBuild: true))
    }

    @Test func everyShortcutTheDesignListsCanBeShown() {
        let sheet = KeyboardShortcutsViewModel(shortcuts: Shortcut.all)
        #expect(sheet.sections.map(\.group) == Shortcut.Group.allCases)
        #expect(sheet.sections.flatMap(\.shortcuts) == Shortcut.all)
    }

    @Test func aGroupWithNothingListedIsLeftOut() {
        let sheet = KeyboardShortcutsViewModel(shortcuts: [.addGames, .keyboardShortcuts])
        #expect(sheet.sections.map(\.title) == ["Library", "Windows"])
    }

    @Test func itOpensAndCloses() {
        let sheet = KeyboardShortcutsViewModel()
        #expect(!sheet.isShowing && sheet.canShow)
        sheet.show()
        #expect(sheet.isShowing)
        #expect(!sheet.canShow)
        sheet.close()
        #expect(!sheet.isShowing && sheet.canShow)
    }

    @Test func itDoesntOpenOverAnotherSheet() {
        let cover = Cover()
        let sheet = KeyboardShortcutsViewModel { cover.isOn }
        #expect(!sheet.canShow)
        sheet.show()
        #expect(!sheet.isShowing)
        cover.isOn = false
        sheet.show()
        #expect(sheet.isShowing)
    }

    @Test func itsWordsAreTheDesigns() throws {
        let design = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("documentation/design/darwin/html")
        let main = try String(contentsOf: design.appendingPathComponent("main.html"), encoding: .utf8)
        let layout = try String(contentsOf: design.appendingPathComponent("Layout.dc.html"), encoding: .utf8)
        #expect(main.contains("SH.title = '\(ShortcutsText.title)'"))
        #expect(main.contains("sbtn('\(ShortcutsText.done)', 'btn-primary', { type: 'closeSheet' }"))
        #expect(layout.contains("{ title: 'Help', items: '\(ShortcutsText.title) \(Shortcut.keyboardShortcuts.glyphs)' }"))
    }
}

/// Another sheet over the window, which a test opens and closes.
@MainActor
private final class Cover {
    var isOn = true
}
