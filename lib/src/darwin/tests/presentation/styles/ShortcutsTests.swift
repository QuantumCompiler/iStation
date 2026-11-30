// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import PresentationStyles
import SwiftUI
import Testing

/// The design's keyboard shortcuts as the apps have them (`Shortcut`): the list is the prototype's own
/// (`html/main.html`'s SHORTCUTS), each menu shortcut's menu is the one the Layout board puts it in, each
/// one this build has is bound once, in the command block of that menu that the macOS app's `.commands`
/// installs, in either build — read from the source as the architecture checks read it (`MenuSource`) —
/// and no two menu items share a key.
@Suite struct ShortcutsTests {
    /// lib/src/darwin, located from this file (tests/presentation/styles/ShortcutsTests.swift).
    static let package = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Every shortcut the apps know: the design's list and the ones that stand in for one of its own.
    static let everyShortcut = Shortcut.all + Shortcut.unlisted

    // MARK: The design's list

    /// The prototype's SHORTCUTS: each group's title and its labels and keys, in order.
    static func designsList() throws -> [(title: String, items: [(label: String, keys: String)])] {
        let text = try String(contentsOf: Design.folder.appendingPathComponent("html/main.html"), encoding: .utf8)
        let lines = text.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.hasPrefix("var SHORTCUTS = [") }),
              let end = lines[start...].firstIndex(where: { $0.hasPrefix("];") }) else {
            throw Design.Unreadable(description: "html/main.html has no SHORTCUTS")
        }
        return lines[(start + 1)..<end].compactMap { line in
            guard let title = captures(#"title: '([^']*)'"#, in: line).first?.first else { return nil }
            let items = captures(#"\['([^']*)', '([^']*)'\]"#, in: line).map { (label: $0[0], keys: $0[1]) }
            return (title, items)
        }
    }

    @Test("The list is the design's: its groups, labels and keys, in its order")
    func theListIsTheDesigns() throws {
        let design = try Self.designsList()
        #expect(design.map(\.title) == Shortcut.Group.allCases.map(\.title))
        #expect(design.flatMap(\.items).count == 29)
        for (group, designed) in zip(Shortcut.Group.allCases, design) {
            let ours = Shortcut.all.filter { $0.group == group }
            #expect(ours.map(\.label) == designed.items.map(\.label), "\(group.title)'s labels")
            #expect(ours.map(\.glyphs) == designed.items.map(\.keys), "\(group.title)'s keys")
        }
        #expect(Shortcut.all.map(\.group) == Shortcut.all.map(\.group).sorted { Shortcut.Group.allCases.firstIndex(of: $0)! < Shortcut.Group.allCases.firstIndex(of: $1)! })
    }

    @Test("Each shortcut has its own name, and one that stands in for another names one of the list's")
    func eachShortcutHasItsOwnName() {
        #expect(Set(Self.everyShortcut.map(\.id)).count == Self.everyShortcut.count)
        for shortcut in Shortcut.unlisted {
            let original = Shortcut.all.first { $0.id == shortcut.standsInFor }
            #expect(original?.keyEquivalent == shortcut.keyEquivalent, "\(shortcut.id) stands in for \(shortcut.standsInFor ?? "nothing")")
            #expect(original?.menu == shortcut.menu)
        }
        #expect(Shortcut.all.allSatisfy { $0.standsInFor == nil })
    }

    @Test("Today's shortcuts are on, and each to come is off until the item that brings it lands")
    func theOnesToComeAreOff() {
        let off = Shortcut.all.filter { !$0.isOn }
        #expect(Set(off.map(\.id)) == ["ps1", "ps2", "memoryCards", "saveState", "loadState"])
        #expect(Set(off.map(\.item)) == ["5h", "5k", "5l"])
        // 5g turned Save Screenshot on, with the picture on screen.
        #expect(Shortcut.saveScreenshot.isOn && Shortcut.saveScreenshot.item == "5g")
        // The personal build's own, which 5f turned on: Tools, the debug drawer and recording a trace.
        #expect(Set(Shortcut.all.filter(\.isPersonal).map(\.id)) == ["tools", "debugDrawer", "recordTrace"])
        #expect(Shortcut.all.filter(\.isPersonal).allSatisfy { $0.isOn && $0.item == "5f" && $0.menu == .tools })
        #expect(Shortcut.all.filter(\.isPersonal).allSatisfy { $0.label.hasSuffix("(personal build)") })
        #expect(Shortcut.listed(inPersonalBuild: false) == Shortcut.all.filter { $0.isOn && !$0.isPersonal })
        #expect(Shortcut.listed(inPersonalBuild: true) == Shortcut.all.filter(\.isOn))
    }

    // MARK: The menus

    /// The Layout board's MENUS: each menu's title and the keys its items name.
    static func layoutMenus() throws -> [(title: String, keys: [String])] {
        let text = try String(contentsOf: Design.folder.appendingPathComponent("html/Layout.dc.html"), encoding: .utf8)
        return captures(#"\{ title: '([^']*)', items: '([^']*)' \}"#, in: text).map { row in
            let keys = row[1].components(separatedBy: " · ").compactMap { item in
                item.components(separatedBy: " ").last.flatMap { $0.range(of: "[⌘⌃⌥⇧↩]", options: .regularExpression) != nil ? $0 : nil }
            }
            return (row[0], keys)
        }
    }

    @Test("Each menu shortcut sits in the menu the Layout board puts it in, and the board's every key is one")
    func eachShortcutIsInTheLayoutBoardsMenu() throws {
        let menus = try Self.layoutMenus()
        #expect(menus.map(\.title) == ["iStation", "File", "View", "Game", "Console", "Tools (personal build)", "Help"])
        var unplaced: Set<String> = []
        for shortcut in Self.everyShortcut {
            guard let menu = shortcut.menu else { continue }
            let boards = menus.filter { $0.keys.contains(shortcut.glyphs) }.map(\.title)
            if boards.isEmpty {
                unplaced.insert(shortcut.id)
            } else {
                #expect(boards.count == 1 && boards[0].hasPrefix(menu.title), "\(shortcut.label) is in \(menu.title), the board puts it in \(boards)")
            }
        }
        // The board names no menu for Search and the library's filters: 5d put them in Edit and View.
        #expect(unplaced == ["search", "allGames", "ps1", "ps2", "recentlyPlayed"])
        let menuKeys = Set(Self.everyShortcut.filter { $0.menu != nil }.map(\.glyphs))
        for menu in menus {
            for key in menu.keys {
                #expect(menuKeys.contains(key), "the board's \(menu.title) menu names \(key), which no menu shortcut has")
            }
        }
    }

    /// The keys a Mac app's menus carry from the system: Hide, Hide Others, Quit, Close, Minimize, Undo,
    /// Redo, Cut, Copy, Paste, Select All, Show Toolbar, Help and Emoji & Symbols.
    static let systemKeys: Set<String> = ["⌘H", "⌥⌘H", "⌘Q", "⌘W", "⌘M", "⌘Z", "⇧⌘Z", "⌘X", "⌘C", "⌘V", "⌘A", "⌥⌘T", "⇧⌘/", "⌃⌘Space"]

    @Test("No two menu items share a key, and none takes one of the system's own menus' keys")
    func noTwoMenuItemsShareAKey() {
        let items = Self.everyShortcut.filter { $0.menu != nil }
        for (keys, sharing) in Dictionary(grouping: items, by: \.glyphs) where sharing.count > 1 {
            // Only one that stands in for another, never shown together, shares its key.
            let standIns = sharing.filter { $0.standsInFor != nil }
            let originals = sharing.filter { original in standIns.contains { $0.standsInFor == original.id } }
            #expect(sharing.count == 2 && standIns.count == 1 && originals.count == 1, "\(keys) is \(sharing.map(\.label))")
        }
        for item in items {
            #expect(!Self.systemKeys.contains(item.glyphs), "\(item.label) takes \(item.glyphs), a system menu's key")
        }
    }

    @Test("The menus bind a key exactly as the sheet writes it")
    func theMenusAndTheSheetAgree() {
        for shortcut in Self.everyShortcut {
            guard let key = shortcut.keyEquivalent else {
                #expect(shortcut.key == .upAndDownArrows, "\(shortcut.label) has no key SwiftUI can bind")
                continue
            }
            #expect(Keycap.glyphs(for: key) == shortcut.glyphs, "\(shortcut.label)")
            #expect((shortcut.keyboardShortcut != nil) == shortcut.isAvailable, "\(shortcut.label) is bound only while this build has it")
        }
        // Esc is the Escape key with no modifiers, as SwiftUI's own `.cancelAction` is, so a sheet's or
        // alert's Cancel keeps the key it had.
        #expect(Shortcut.closeWindow.keyEquivalent == KeyboardShortcut(.escape, modifiers: []))
        #expect(Shortcut.closeWindow.keyEquivalent == .cancelAction)
        #expect(Shortcut.addFolder.help("Add Folder") == "Add Folder (⇧⌘O)")
    }

    // MARK: Bound once, in its menu

    /// The package's and the apps' Swift files, read as their menus are written (`MenuSource`).
    static func source() throws -> MenuSource {
        try MenuSource.load(package: package)
    }

    @Test("Each menu shortcut this build has is bound exactly once, in the command block of the menu its kind names, and nothing binds one it doesn't have")
    func eachMenuShortcutIsBoundOnce() throws {
        let source = try Self.source()
        // The places LibraryPlace gives, Tools among them as its file is written, under #if PERSONAL_BUILD.
        #expect(source.libraryPlaces.map(\.shortcut) == ["allGames", "recentlyPlayed", "bios", "tools"])
        let violations = source.violations(of: Self.everyShortcut)
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")
        let app = try String(contentsOf: Self.package.appendingPathComponent("apps/macos/Sources/iStationApp.swift"), encoding: .utf8)
        #expect(app.contains("        Settings {"), "Settings… (⌘,) comes with the macOS app's Settings scene")
    }

    /// The apps' files with `old` replaced by `new` in the one whose path ends with `suffix`.
    static func planted(_ old: String, _ new: String, in suffix: String, of source: MenuSource? = nil) throws -> MenuSource {
        try #require(try (source ?? Self.source()).planting(in: suffix, old, new), "\(suffix) no longer holds the code the plant changes")
    }

    /// Where `source`'s file whose path ends with `suffix` holds `literal`, as a failure names it
    /// ("LibraryCommands.swift:79"): found by what the line holds, never pinned to its number, so a line
    /// added elsewhere in the file breaks no expectation.
    static func location(of literal: String, in suffix: String, of source: MenuSource) throws -> String {
        let line = try #require(source.line(holding: literal, in: suffix), "\(suffix) holds \(literal) other than on one line")
        return "\(suffix.components(separatedBy: "/").last ?? suffix):\(line)"
    }

    @Test("The menu check fails on a menu shortcut bound outside any menu's command block, as on a toolbar button alone")
    func theMenuCheckCatchesABindingOutsideTheMenus() throws {
        let unbound = try Self.planted("\n                .shortcut(.fullScreen)\n", "\n", in: "player/Views/PlayerWindow.swift")
        #expect(unbound.violations(of: Self.everyShortcut) == ["Full screen (⌃⌘F) is bound 0 times in the menus"])
        let toolbar = try Self.planted(
            "            .help(Shortcut.fullScreen.help(\"Full screen\"))",
            "            .shortcut(.fullScreen)\n            .help(Shortcut.fullScreen.help(\"Full screen\"))",
            in: "player/Views/PlayerWindow.swift", of: unbound)
        let violations = toolbar.violations(of: Self.everyShortcut)
        #expect(violations.count == 1 && violations[0].hasPrefix("Full screen (⌃⌘F) is bound at PlayerWindow.swift:")
                && violations[0].hasSuffix(", outside any menu's command block"), "\(violations)")
        // A second binding in the form a component writes, on the library toolbar's Add Games, binds ⌘O twice.
        let twice = try Self.planted(
            "            .help(LibraryText.addGamesHelp)\n",
            "            .keyboardShortcut(Shortcut.addGames.keyboardShortcut)\n            .help(LibraryText.addGamesHelp)\n",
            in: "library/Views/LibraryView.swift")
        let doubled = twice.violations(of: Self.everyShortcut)
        let second = try Self.location(of: ".keyboardShortcut(Shortcut.addGames.keyboardShortcut)", in: "library/Views/LibraryView.swift", of: twice)
        #expect(doubled.count == 2 && doubled[0] == "Add Games… (⌘O) is bound 2 times in the menus"
                && doubled[1].hasPrefix("Add Games… (⌘O) is bound at \(second) through LibraryView.swift:")
                && doubled[1].hasSuffix(", outside any menu's command block"), "\(doubled)")
    }

    @Test("The menu check fails on a menu shortcut bound in another menu than its kind names")
    func theMenuCheckCatchesTheWrongMenu() throws {
        let search = try Self.planted("CommandGroup(after: .textEditing) {", "CommandGroup(after: .importExport) {", in: "library/Views/LibraryCommands.swift")
            .violations(of: Self.everyShortcut)
        #expect(search.count == 1 && search[0].hasPrefix("Search (⌘F) is bound in CommandGroup(after: .importExport) at LibraryCommands.swift:")
                && search[0].hasSuffix(", not in the Edit menu"), "\(search)")
        // The BIOS place reaches the Console menu as BIOSCommands' trailing closure, which it puts there.
        let bios = try Self.planted("CommandMenu(Shortcut.Menu.console.title) {", "CommandMenu(Shortcut.Menu.game.title) {", in: "bios/Views/BIOSCommands.swift")
            .violations(of: Self.everyShortcut)
        #expect(bios.count == 1 && bios[0].hasPrefix("BIOS (⌘6) is bound in CommandMenu(Shortcut.Menu.game.title) at LibraryCommands.swift:")
                && bios[0].contains(" through iStationApp.swift:") && bios[0].hasSuffix(", not in the Console menu"), "\(bios)")
        // A second Game info, in the form a component writes, in the File menu.
        let addGames = "                Button(LibraryText.addGames) { library.chooseGames() }\n"
        let infoSource = try Self.planted(addGames, "                Button(LibraryText.showGameInfo) { library.toggleInfo() }.keyboardShortcut(Shortcut.gameInfo.keyboardShortcut)\n" + addGames, in: "library/Views/LibraryCommands.swift")
        let infoAt = try Self.location(of: ".keyboardShortcut(Shortcut.gameInfo.keyboardShortcut)", in: "library/Views/LibraryCommands.swift", of: infoSource)
        let info = infoSource.violations(of: Self.everyShortcut)
        #expect(info == ["Show or hide game info (⌘I) is bound 2 times in the menus", "Show or hide game info (⌘I) is bound in CommandGroup(after: .newItem) at \(infoAt), not in the View menu"], "\(info)")
    }

    @Test("The menu check reads every form a binding takes: one it can't name fails, a module-qualified one counts, a raw string before one hides none")
    func theMenuCheckReadsEveryBinding() throws {
        let commands = "library/Views/LibraryCommands.swift"
        let addGames = "                Button(LibraryText.addGames) { library.chooseGames() }\n"
        // A shortcut worked out by a call names none the check can follow, so it fails rather than pass unseen.
        let called = try Self.planted(addGames, "                Button(LibraryText.search) { search?.focus() }.shortcut(Self.findKey())\n" + addGames, in: commands)
        let calledAt = try Self.location(of: ".shortcut(Self.findKey())", in: commands, of: called)
        #expect(called.violations(of: Self.everyShortcut) == ["\(calledAt) binds ?Self.findKey(), which names no shortcut: bind .shortcut(.name)"])
        // A second Search, in the File menu: module-qualified, or after a raw string that holds a quote and a URL.
        for line in [
            "Button(LibraryText.search) { search?.focus() }.keyboardShortcut(PresentationStyles.Shortcut.search.keyboardShortcut)",
            "Button(LibraryText.search) { search?.focus() }.shortcut(PresentationStyles.Shortcut.search)",
            "Button(LibraryText.search) { _ = #\"say \"hi\"#; _ = \"https://example.invalid\" }.shortcut(.search)",
        ] {
            let planted = try Self.planted(addGames, "                " + line + "\n" + addGames, in: commands)
            let at = try Self.location(of: line, in: commands, of: planted)
            #expect(planted.violations(of: Self.everyShortcut) == [
                "Search (⌘F) is bound 2 times in the menus", "Search (⌘F) is bound in CommandGroup(after: .newItem) at \(at), not in the Edit menu",
            ], "\(line)")
        }
    }

    @Test("The menu check fails on a command block the macOS app's .commands doesn't install")
    func theMenuCheckCatchesACommandsTypeLeftOut() throws {
        let source = try Self.source()
        let help = try Self.planted("            KeyboardShortcutsCommands(viewModel: shortcuts, windowID: Self.mainWindowID)\n", "", in: "apps/macos/Sources/iStationApp.swift", of: source)
            .violations(of: Self.everyShortcut)
        let helpAt = try Self.location(of: ".shortcut(.keyboardShortcuts)", in: "shortcuts/Views/KeyboardShortcutsCommands.swift", of: source)
        #expect(help == ["Keyboard Shortcuts (⌘/) is bound in CommandGroup(replacing: .help) at \(helpAt), in KeyboardShortcutsCommands, which the macOS app's .commands doesn't install"], "\(help)")
        let library = try Self.planted("            LibraryCommands(library: library, isShown: { pane.hasBIOS }, isActive: { showsLibrary })\n", "", in: "apps/macos/Sources/iStationApp.swift", of: source)
            .violations(of: Self.everyShortcut)
        #expect(library.count == 8 && library.allSatisfy { $0.hasSuffix(", in LibraryCommands, which the macOS app's .commands doesn't install") }, "\(library)")
        let addGamesAt = try Self.location(of: ".shortcut(.addGames)", in: "library/Views/LibraryCommands.swift", of: source)
        #expect(library.first == "Add Games… (⌘O) is bound in CommandGroup(after: .newItem) at \(addGamesAt), in LibraryCommands, which the macOS app's .commands doesn't install", "\(library)")
    }

    @Test("The menu check fails on a menu shortcut bound only under #if DEBUG or #if PERSONAL_BUILD, which leaves it out of the other build")
    func theMenuCheckCatchesABuildLeftWithout() throws {
        let item = "                Button(library.showsInfo ? LibraryText.hideGameInfo : LibraryText.showGameInfo) { library.toggleInfo() }\n"
            + "                    .shortcut(.gameInfo)\n                    .disabled(!acts || !library.canToggleInfo)\n"
        let commands = "library/Views/LibraryCommands.swift"
        let debugSource = try Self.planted(item, "#if DEBUG\n" + item + "#endif\n", in: commands)
        let debug = debugSource.violations(of: Self.everyShortcut)
        let debugAt = try Self.location(of: ".shortcut(.gameInfo)", in: commands, of: debugSource)
        #expect(debug == ["Show or hide game info (⌘I) is bound at \(debugAt) only under #if DEBUG, so the other build has no such item"], "\(debug)")
        let personal = try Self.planted(item, "#if PERSONAL_BUILD\n" + item + "#endif\n", in: commands)
        let personalAt = try Self.location(of: ".shortcut(.gameInfo)", in: commands, of: personal)
        let left = "Show or hide game info (⌘I) is bound at \(personalAt) only under #if PERSONAL_BUILD, so the other build has no such item"
        #expect(personal.violations(of: Self.everyShortcut, inPersonalBuild: true) == [left])
        #expect(personal.violations(of: Self.everyShortcut, inPersonalBuild: false) == ["Show or hide game info (⌘I) is bound 0 times in the menus", left])
        // A directive a parenthesis or a tab follows is one, and an #elseif's branch sits under what the
        // branches before it leave: here, only a build without PERSONAL_BUILD.
        for (opening, condition) in [
            ("#if(DEBUG)\n", "(DEBUG)"), ("#if PERSONAL_BUILD\n#elseif(os(macOS))\n", "!(PERSONAL_BUILD) && (os(macOS))"),
            ("#if PERSONAL_BUILD\n#elseif\tos(macOS)\n", "!(PERSONAL_BUILD) && os(macOS)"),
        ] {
            let branch = try Self.planted(item, opening + item + "#endif\n", in: commands)
            let at = try Self.location(of: ".shortcut(.gameInfo)", in: commands, of: branch)
            #expect(branch.violations(of: Self.everyShortcut) == ["Show or hide game info (⌘I) is bound at \(at) only under #if \(condition), so the other build has no such item"], "\(opening)")
        }
        // A Commands type installed only in one build leaves its every item out of the other.
        let help = "            KeyboardShortcutsCommands(viewModel: shortcuts, windowID: Self.mainWindowID)\n"
        let installedSource = try Self.planted(help, "            #if DEBUG\n" + help + "            #endif\n", in: "apps/macos/Sources/iStationApp.swift")
        let installed = installedSource.violations(of: Self.everyShortcut)
        let binding = try Self.location(of: ".shortcut(.keyboardShortcuts)", in: "shortcuts/Views/KeyboardShortcutsCommands.swift", of: installedSource)
        let installation = try Self.location(of: "KeyboardShortcutsCommands(viewModel: shortcuts", in: "apps/macos/Sources/iStationApp.swift", of: installedSource)
        #expect(installed == ["Keyboard Shortcuts (⌘/) is bound at \(binding) only under #if DEBUG at \(installation), so the other build has no such item"], "\(installed)")
    }

    @Test("The menu check holds a personal build's own shortcut to #if PERSONAL_BUILD, and leaves it out of the other build")
    func theMenuCheckKeepsAPersonalShortcutPersonal() throws {
        // The Tools menu as 5f wrote it: Tools (⌘7), Debug Drawer (⌥⌘D) and Record a Trace… (⇧⌘R), each bound
        // once in it under #if PERSONAL_BUILD, so a personal build has all three and the other build none.
        let source = try Self.source()
        let app = "apps/macos/Sources/iStationApp.swift"
        #expect(source.violations(of: Self.everyShortcut, inPersonalBuild: true).isEmpty, "\(source.violations(of: Self.everyShortcut, inPersonalBuild: true))")
        #expect(source.violations(of: Self.everyShortcut, inPersonalBuild: false).isEmpty, "\(source.violations(of: Self.everyShortcut, inPersonalBuild: false))")
        let toolsMenu = source.bindings().filter { $0.place == .block("CommandMenu(Shortcut.Menu.tools.title)", .tools) }
        #expect(Set(toolsMenu.map(\.name)) == ["tools", "debugDrawer", "recordTrace"] && toolsMenu.count == 3, "\(toolsMenu.map(\.name))")
        #expect(toolsMenu.allSatisfy { $0.isPersonalOnly && !$0.isCompiled(inPersonalBuild: false) })
        // Its guard taken away, the Tools place's item — a library item, whose binding no guard of its own
        // holds — is a personal build's own bound outside it, and a build without it binds it. (The other
        // two are views of personal-only files, which the compiler refuses in that build.)
        let opening = "            #if PERSONAL_BUILD\n            // The personal build's Tools menu"
        let closing = "{ library.go(to: .tools) }\n            }\n            #endif\n"
        let opened = try Self.planted(opening, "            // The personal build's Tools menu", in: app)
        let unguarded = try Self.planted(closing, "{ library.go(to: .tools) }\n            }\n", in: app, of: opened)
        let binding = try Self.location(of: ".shortcut(place.shortcut)", in: "library/Views/LibraryCommands.swift", of: unguarded)
        let site = try Self.location(of: "LibraryMenuItem.place(.tools, of: library)", in: app, of: unguarded)
        let outside = "Tools (personal build) (⌘7) is a personal build's own, bound at \(binding) through \(site) outside #if PERSONAL_BUILD"
        #expect(unguarded.violations(of: Self.everyShortcut, inPersonalBuild: true) == [outside])
        #expect(unguarded.violations(of: Self.everyShortcut, inPersonalBuild: false) == [outside, "Tools (personal build) is bound in a build without it: a personal build's own sits under #if PERSONAL_BUILD"])
        // A personal build's own bound outside its guard in a view of its own is caught too: Tools (⌘7) on a
        // button in the library's toolbar.
        let help = "            KeyboardShortcutsCommands(viewModel: shortcuts, windowID: Self.mainWindowID)\n"
        let menu = "            CommandMenu(Shortcut.Menu.tools.title) {\n                Button(LibraryText.tools) { library.go(to: .tools) }\n                    .shortcut(.tools)\n            }\n"
        let twice = try Self.planted(help, help + menu, in: app)
        let plantedAt = try Self.location(of: "                    .shortcut(.tools)", in: app, of: twice)
        #expect(twice.violations(of: Self.everyShortcut, inPersonalBuild: true) == [
            "Tools (personal build) (⌘7) is bound 2 times in the menus",
            "Tools (personal build) (⌘7) is a personal build's own, bound at \(plantedAt) outside #if PERSONAL_BUILD",
        ])
    }

    @Test("The menu check fails on a library place dropped from the View menu, or put there as well as in its own")
    func theMenuCheckCatchesAPlaceDropped() throws {
        let dropped = try Self.planted("ForEach(LibraryPlace.Section.library.places) { place in", "ForEach([LibraryPlace.allGames]) { place in", in: "library/Views/LibraryCommands.swift")
            .violations(of: Self.everyShortcut)
        #expect(dropped == ["Recently Played (⌘4) is bound 0 times in the menus"])
        let twice = try Self.planted("ForEach(LibraryPlace.Section.library.places) { place in", "ForEach(LibraryPlace.allCases) { place in", in: "library/Views/LibraryCommands.swift")
            .violations(of: Self.everyShortcut)
        let bios = twice.filter { $0.hasPrefix("BIOS (⌘6)") }
        #expect(bios.count == 2 && bios[0] == "BIOS (⌘6) is bound 2 times in the menus"
                && bios[1].hasPrefix("BIOS (⌘6) is bound in CommandGroup(before: .toolbar) at LibraryCommands.swift:"), "\(twice)")
        // Every place is made there, Tools (⌘7) too, outside the guard its own menu keeps it under.
        let tools = twice.filter { !$0.hasPrefix("BIOS (⌘6)") }
        #expect(!tools.isEmpty && tools.allSatisfy { $0.hasPrefix("Tools (personal build)") }
                && tools.contains { $0.hasSuffix("outside #if PERSONAL_BUILD") }, "\(twice)")
        // A place left out inside the ForEach can't be followed, so the check fails rather than count it.
        let site = "                    LibraryMenuItem.place(place, of: library, isActive: isActive)\n"
        let skippedSource = try Self.planted(site, "                    if place != .recentlyPlayed {\n    " + site + "                    }\n", in: "library/Views/LibraryCommands.swift")
        let skipped = skippedSource.violations(of: Self.everyShortcut)
        let placeBinding = try Self.location(of: ".shortcut(place.shortcut)", in: "library/Views/LibraryCommands.swift", of: skippedSource)
        let placeSite = try Self.location(of: "LibraryMenuItem.place(place, of: library, isActive: isActive)", in: "library/Views/LibraryCommands.swift", of: skippedSource)
        #expect(skipped.count == 3 && skipped[0].hasPrefix("\(placeBinding) through \(placeSite) binds ?place.shortcut")
                && skipped[1] == "All Games (⌘1) is bound 0 times in the menus" && skipped[2] == "Recently Played (⌘4) is bound 0 times in the menus", "\(skipped)")
        // A second way to make a place's item, used in the Game menu, makes the BIOS place there too.
        let factory = "    public var body: some View {\n"
        let second = try Self.planted(
            factory,
            "    public static func biosPlace(of library: LibraryViewModel, isActive: @escaping @MainActor () -> Bool) -> LibraryMenuItem {\n"
                + "        LibraryMenuItem(kind: .place(.bios), library: library, isActive: isActive)\n    }\n\n" + factory,
            in: "library/Views/LibraryCommands.swift")
        let usedSource = try Self.planted("                LibraryMenuItem.play(library) { showsLibrary }\n", "                LibraryMenuItem.play(library) { showsLibrary }\n                LibraryMenuItem.biosPlace(of: library) { showsLibrary }\n", in: "apps/macos/Sources/iStationApp.swift", of: second)
        let used = usedSource.violations(of: Self.everyShortcut)
        let biosSite = try Self.location(of: "LibraryMenuItem.biosPlace(of: library) { showsLibrary }", in: "apps/macos/Sources/iStationApp.swift", of: usedSource)
        #expect(used.count == 1 && used[0].hasPrefix("LibraryCommands.swift:") && used[0].contains(" through \(biosSite) binds ?place.shortcut"), "\(used)")
    }

    /// What lets AppKit add its own Enter Full Screen (⌃⌘F) beside the player's in some build: the macOS
    /// app not registering `NSFullScreenMenuItemEverywhere` false, or registering it only under an `#if`
    /// that one routine or configuration decides (`PERSONAL_BUILD`, `DEBUG`).
    static func fullScreenRegistrationViolations(in source: MenuSource) -> [String] {
        let registrations = source.occurrences(of: #"UserDefaults\.standard\.register\(defaults:\s*(\[[^\]]*\])"#, onLinesContaining: "register(")
            .filter { $0.path == "apps/macos/Sources/iStationApp.swift" && $0.groups[0].contains("\"NSFullScreenMenuItemEverywhere\": false") }
        guard !registrations.isEmpty else {
            return ["the macOS app doesn't register NSFullScreenMenuItemEverywhere false, so AppKit adds a second ⌃⌘F"]
        }
        return registrations.flatMap { registration in
            registration.conditions.filter { $0.condition.contains("PERSONAL_BUILD") || $0.condition.contains("DEBUG") }.map {
                "\(registration.location) registers NSFullScreenMenuItemEverywhere false only under #if \($0.condition)\($0.inElse ? "'s #else" : ""), so the other build gets AppKit's second ⌃⌘F"
            }
        }
    }

    @Test("One menu item holds ⌃⌘F: the player's Full Screen sits in the View menu, and AppKit adds none of its own in either build")
    func fullScreenHasOneMenuItem() throws {
        let source = try Self.source()
        #expect(Self.fullScreenRegistrationViolations(in: source).isEmpty, "\(Self.fullScreenRegistrationViolations(in: source))")
        let registration = "        UserDefaults.standard.register(defaults: [\"NSFullScreenMenuItemEverywhere\": false])\n"
        let personalOnly = try Self.planted(registration, "#if PERSONAL_BUILD\n" + registration + "#endif\n", in: "apps/macos/Sources/iStationApp.swift")
        #expect(Self.fullScreenRegistrationViolations(in: personalOnly).first?.hasSuffix("only under #if PERSONAL_BUILD, so the other build gets AppKit's second ⌃⌘F") == true)
        let missing = try Self.planted(registration, "", in: "apps/macos/Sources/iStationApp.swift")
        #expect(Self.fullScreenRegistrationViolations(in: missing).count == 1)
        // A directive a parenthesis follows is one.
        let parenthesized = try Self.planted(registration, "        #if(DEBUG)\n" + registration + "        #endif\n", in: "apps/macos/Sources/iStationApp.swift")
        #expect(Self.fullScreenRegistrationViolations(in: parenthesized).first?.hasSuffix("only under #if (DEBUG), so the other build gets AppKit's second ⌃⌘F") == true, "\(Self.fullScreenRegistrationViolations(in: parenthesized))")
        // The one binding sits in the command block of the menu the list puts Full Screen in.
        let menu = try #require(Shortcut.fullScreen.menu)
        let places = source.bindings().filter { $0.name == Shortcut.fullScreen.id }.map(\.place)
        #expect(places.count == 1 && places.allSatisfy { if case .block(_, menu) = $0 { true } else { false } }, "Full Screen is bound in \(places), not once in the \(menu.title) menu")
    }

    // MARK: Esc

    /// The macOS app's source file, which holds its scenes and its menus.
    static let app = MenuSource.appPath

    /// The macOS app's window scenes besides the main one: each `Window`, `WindowGroup`, `UtilityWindow` or
    /// `Settings` scene in the app's body but the main window's (`id: Self.mainWindowID`), with or without
    /// its parentheses and whether its content follows on its line or the next, by the head of its block,
    /// with the identifier its content passes `closesOnEscape(windowID:)` — a window scene's own `id:`
    /// ("" for one that names none, which can't close by one), nil for Settings, whose scene gives none —
    /// and where the scene is written. It reads the app's file line by line: a scene type declared in
    /// another file, or a scene written across lines, is review's.
    static func escapingScenes(in source: MenuSource) -> [(scene: String, windowID: String, at: MenuSource.Occurrence)] {
        source.occurrences(of: #"^\s*((?:Window|WindowGroup|UtilityWindow)(?:\s*\((.*?)\))?|Settings)\s*\{"#)
            .filter { $0.path == app && $0.frames.contains { $0.head.contains("some Scene") } }
            .compactMap { scene in
                guard scene.groups[0] != "Settings" else { return (scene.groups[0], "nil", scene) }
                let id = MenuSource.match(#"\bid:\s*(.+?)\s*(?:,|$)"#, in: scene.groups[1])?[1] ?? ""
                return id == "Self.mainWindowID" ? nil : (scene.groups[0], id, scene)
            }
    }

    /// What keeps the design's Esc — which closes an open window once no sheet or alert is over it — from
    /// closing each of the macOS app's window scenes besides the main one (`escapingScenes(in:)`), read from the
    /// app's source: a window scene that names no `id:`, so its window can't close by one; a scene whose
    /// content doesn't apply `closesOnEscape(windowID:)` with its identifier, or applies it only under an
    /// `#if` on `DEBUG` or `PERSONAL_BUILD` beyond any the scene sits under; `View.closesOnEscape(windowID:)`,
    /// in an `extension View`, not applying `ClosesOnEscape(windowID: windowID)`, or only under such an
    /// `#if`; and `ClosesOnEscape` not closing the window in the exit command it puts on the window's content
    /// itself (`content.onExitCommand`, whose focus is the window's, not a background's that never takes
    /// it), with `dismissWindow(id:)` given an identifier and the key window's `performClose(_:)` without
    /// one, or doing so only under such an `#if`. A sheet's or alert's own exit command wins while it
    /// shows: it is another window's. The exit command is AppKit's cancel (`cancelOperation(_:)`), which
    /// ⌘. likely sends too while no enabled menu item takes ⌘. — unmeasured, since no app is launched here.
    static func escapeViolations(in source: MenuSource) -> [String] {
        var violations: [String] = []
        let applied = source.occurrences(of: #"\.closesOnEscape\(windowID:\s*([^)]*?)\s*\)"#, onLinesContaining: "closesOnEscape")
            .filter { $0.path == app }
        for (scene, windowID, at) in escapingScenes(in: source) {
            guard !windowID.isEmpty else {
                violations.append("the \(scene) scene names no id:, so Esc can't close its window by one: give it an id: and apply .closesOnEscape(windowID:) with it")
                continue
            }
            let inScene = applied.filter { $0.groups[0] == windowID && $0.frames.contains { $0.head == scene } }
            if inScene.isEmpty {
                violations.append("the \(scene) scene's content doesn't close its window on Esc: apply .closesOnEscape(windowID: \(windowID))")
            }
            for occurrence in inScene {
                for frame in occurrence.conditions.dropFirst(at.conditions.count) where MenuSource.namesABuild(frame.condition) {
                    violations.append("the \(scene) scene's content closes its window on Esc at \(occurrence.location) only under #if \(frame.condition)\(frame.inElse ? "'s #else" : ""), so the other build doesn't")
                }
            }
        }
        let inHandler = { (occurrence: MenuSource.Occurrence) in
            occurrence.frames.contains { MenuSource.declaredType($0.head) == "ClosesOnEscape" } && occurrence.frames.contains { $0.head == "content.onExitCommand" }
        }
        for (call, closes) in [(#"\bdismissWindow\(id:\s*windowID\)"#, "the window its identifier names"), (#"\bNSApp\.keyWindow\?\.performClose\(nil\)"#, "the Settings window")] {
            let handled = source.occurrences(of: call).filter(inHandler)
            if handled.isEmpty {
                violations.append("ClosesOnEscape doesn't close \(closes) on the exit command")
            }
            for occurrence in handled {
                for frame in occurrence.conditions where MenuSource.namesABuild(frame.condition) {
                    violations.append("ClosesOnEscape closes \(closes) at \(occurrence.location) only under #if \(frame.condition)\(frame.inElse ? "'s #else" : ""), so the other build doesn't")
                }
            }
        }
        let applies = source.occurrences(of: #"(?<![\w])\.?\s*modifier\s*\(\s*ClosesOnEscape\s*\(\s*windowID:\s*windowID\s*\)\s*\)"#, onLinesContaining: "ClosesOnEscape")
            .filter { occurrence in
                occurrence.frames.contains { MenuSource.match(#"\bextension\s+View\b"#, in: $0.head) != nil }
                    && occurrence.frames.contains { MenuSource.match(#"\bfunc\s+closesOnEscape\s*\(\s*windowID\s*:"#, in: $0.head) != nil }
            }
        if applies.isEmpty {
            violations.append("View.closesOnEscape(windowID:) doesn't apply ClosesOnEscape(windowID: windowID), so no scene's content closes on Esc")
        }
        for occurrence in applies {
            for frame in occurrence.conditions where MenuSource.namesABuild(frame.condition) {
                violations.append("View.closesOnEscape(windowID:) applies ClosesOnEscape at \(occurrence.location) only under #if \(frame.condition)\(frame.inElse ? "'s #else" : ""), so the other build doesn't")
            }
        }
        return violations
    }

    @Test("Esc closes the macOS app's Settings and Acknowledgements windows, as the design's Esc closes any open window")
    func escClosesTheOtherWindows() throws {
        let source = try Self.source()
        #expect(Self.escapingScenes(in: source).map(\.windowID) == ["AppMenuCommands.acknowledgementsWindowID", "nil"])
        #expect(Self.escapeViolations(in: source).isEmpty, "\(Self.escapeViolations(in: source))")
        let applied = "\n                .closesOnEscape(windowID: nil)\n"
        let settings = try Self.planted(applied, "\n", in: "apps/macos/Sources/iStationApp.swift", of: source)
        #expect(Self.escapeViolations(in: settings) == ["the Settings scene's content doesn't close its window on Esc: apply .closesOnEscape(windowID: nil)"])
        let unhandled = try Self.planted(".onExitCommand {", ".onTapGesture {", in: "apps/macos/Sources/ClosesOnEscape.swift", of: source)
        #expect(Self.escapeViolations(in: unhandled) == [
            "ClosesOnEscape doesn't close the window its identifier names on the exit command", "ClosesOnEscape doesn't close the Settings window on the exit command",
        ])
        // Esc left out of one build: the scene's call, or the handler, under an #if.
        for (opening, condition) in [("#if DEBUG", "DEBUG"), ("#if(DEBUG)", "(DEBUG)")] {
            let debugOnly = try Self.planted(applied, "\n                \(opening)\n                .closesOnEscape(windowID: nil)\n                #endif\n", in: "apps/macos/Sources/iStationApp.swift", of: source)
            let at = try Self.location(of: ".closesOnEscape(windowID: nil)", in: "apps/macos/Sources/iStationApp.swift", of: debugOnly)
            #expect(Self.escapeViolations(in: debugOnly) == ["the Settings scene's content closes its window on Esc at \(at) only under #if \(condition), so the other build doesn't"], "\(opening)")
        }
        let handler = try Self.planted("        content.onExitCommand {\n", "        #if DEBUG\n        content.onExitCommand {\n", in: "apps/macos/Sources/ClosesOnEscape.swift", of: source)
        let handlerDebugOnly = try Self.planted("            }\n        }\n    }\n}\n", "            }\n        }\n        #else\n        content\n        #endif\n    }\n}\n", in: "apps/macos/Sources/ClosesOnEscape.swift", of: handler)
        let dismissedAt = try Self.location(of: "dismissWindow(id: windowID)", in: "apps/macos/Sources/ClosesOnEscape.swift", of: handlerDebugOnly)
        let closedAt = try Self.location(of: "NSApp.keyWindow?.performClose(nil)", in: "apps/macos/Sources/ClosesOnEscape.swift", of: handlerDebugOnly)
        #expect(Self.escapeViolations(in: handlerDebugOnly) == [
            "ClosesOnEscape closes the window its identifier names at \(dismissedAt) only under #if DEBUG, so the other build doesn't",
            "ClosesOnEscape closes the Settings window at \(closedAt) only under #if DEBUG, so the other build doesn't",
        ])
        // The handler on a view that never has focus, and a window that never closes on Esc.
        let inBackground = try Self.planted("        content.onExitCommand {\n", "        content.background { Color.clear.onExitCommand {\n", in: "apps/macos/Sources/ClosesOnEscape.swift", of: source)
        let background = try Self.planted("            }\n        }\n    }\n}\n", "            }\n        } }\n    }\n}\n", in: "apps/macos/Sources/ClosesOnEscape.swift", of: inBackground)
        #expect(Self.escapeViolations(in: background) == [
            "ClosesOnEscape doesn't close the window its identifier names on the exit command", "ClosesOnEscape doesn't close the Settings window on the exit command",
        ])
        let log = try Self.planted("        // Settings… (⌘,) in the app menu comes with the scene.\n", "        Window(\"Log\", id: \"log\") {\n            Text(\"Log\")\n        }\n\n        // Settings… (⌘,) in the app menu comes with the scene.\n", in: "apps/macos/Sources/iStationApp.swift", of: source)
        #expect(Self.escapingScenes(in: log).map(\.windowID) == ["AppMenuCommands.acknowledgementsWindowID", "\"log\"", "nil"])
        #expect(Self.escapeViolations(in: log) == ["the Window(\"Log\", id: \"log\") scene's content doesn't close its window on Esc: apply .closesOnEscape(windowID: \"log\")"])
        // A scene written on one line, or with no parentheses, is a scene too; a window scene that names no
        // id: can't close its window by one.
        let settingsComment = "        // Settings… (⌘,) in the app menu comes with the scene.\n"
        let oneLine = try Self.planted(settingsComment, "        Window(\"Log\", id: \"log\") { Text(\"Log\") }\n\n" + settingsComment, in: "apps/macos/Sources/iStationApp.swift", of: source)
        #expect(Self.escapingScenes(in: oneLine).map(\.windowID) == ["AppMenuCommands.acknowledgementsWindowID", "\"log\"", "nil"])
        #expect(Self.escapeViolations(in: oneLine) == ["the Window(\"Log\", id: \"log\") scene's content doesn't close its window on Esc: apply .closesOnEscape(windowID: \"log\")"])
        let oneLineCloses = try Self.planted(settingsComment, "        Window(\"Log\", id: \"log\") { Text(\"Log\").closesOnEscape(windowID: \"log\") }\n\n" + settingsComment, in: "apps/macos/Sources/iStationApp.swift", of: source)
        #expect(Self.escapeViolations(in: oneLineCloses).isEmpty, "\(Self.escapeViolations(in: oneLineCloses))")
        let group = try Self.planted(settingsComment, "        WindowGroup {\n            Text(\"Log\")\n                .closesOnEscape(windowID: nil)\n        }\n\n" + settingsComment, in: "apps/macos/Sources/iStationApp.swift", of: source)
        #expect(Self.escapingScenes(in: group).map(\.windowID) == ["AppMenuCommands.acknowledgementsWindowID", "", "nil"])
        #expect(Self.escapeViolations(in: group) == ["the WindowGroup scene names no id:, so Esc can't close its window by one: give it an id: and apply .closesOnEscape(windowID:) with it"])
        // closesOnEscape(windowID:) applies ClosesOnEscape, in either build.
        let modifier = "        modifier(ClosesOnEscape(windowID: windowID))\n"
        let returnsSelf = try Self.planted(modifier, "        self\n", in: "apps/macos/Sources/ClosesOnEscape.swift", of: source)
        #expect(Self.escapeViolations(in: returnsSelf) == ["View.closesOnEscape(windowID:) doesn't apply ClosesOnEscape(windowID: windowID), so no scene's content closes on Esc"])
        let modifierDebugOnly = try Self.planted(modifier, "        #if DEBUG\n" + modifier + "        #else\n        self\n        #endif\n", in: "apps/macos/Sources/ClosesOnEscape.swift", of: source)
        let appliedAt = try Self.location(of: "modifier(ClosesOnEscape(windowID: windowID))", in: "apps/macos/Sources/ClosesOnEscape.swift", of: modifierDebugOnly)
        #expect(Self.escapeViolations(in: modifierDebugOnly) == ["View.closesOnEscape(windowID:) applies ClosesOnEscape at \(appliedAt) only under #if DEBUG, so the other build doesn't"])
    }

    /// Every match's capture groups, each group that took part.
    static func captures(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
        }
    }
}
