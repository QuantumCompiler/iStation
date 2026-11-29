// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// One of the design's keyboard shortcuts, as `html/main.html`'s SHORTCUTS lists them and the Layout
/// board puts them in the menus: its group and label in the Keyboard Shortcuts sheet, its key and
/// modifiers, where it acts — a menu item, the system's own menu item, or a key that acts where it
/// applies — and the backlog item that brings it.
///
/// Where each key is defined — `ShortcutBinding.swift` and `Keycap.swift` translate it, the only other
/// files that write one: the menus and buttons bind theirs from it (`shortcut(_:)`), and the Keyboard
/// Shortcuts sheet lists it, so the two can't disagree. A shortcut whose feature doesn't exist
/// yet is in the list but off — no menu binds it and the sheet leaves it out — until the item that
/// brings it turns it on; a personal build's own acts only in personal builds.
public struct Shortcut: Sendable, Hashable, Identifiable {
    /// The groups the Keyboard Shortcuts sheet lists them under, in its order.
    public enum Group: String, Sendable, CaseIterable, Identifiable {
        /// The library window's keys.
        case library
        /// The player's keys.
        case playing
        /// The other windows' keys, and closing them.
        case windows
        /// A running job's keys, and the personal build's tools.
        case jobsAndTools

        /// Its heading, as the design writes it: "Library", "Jobs and tools".
        public var title: String {
            switch self {
            case .library: "Library"
            case .playing: "Playing"
            case .windows: "Windows"
            case .jobsAndTools: "Jobs and tools"
            }
        }

        /// The group itself.
        public var id: Self { self }
    }

    /// The menu bar's menus, as the Layout board names them.
    public enum Menu: String, Sendable, CaseIterable {
        /// The app's own menu: About, Acknowledgements…, Settings….
        case app
        /// File.
        case file
        /// Edit.
        case edit
        /// View.
        case view
        /// Game.
        case game
        /// Console.
        case console
        /// Tools, in personal builds.
        case tools
        /// Help.
        case help

        /// Its title in the menu bar: "iStation", "Game".
        public var title: String {
            switch self {
            case .app: "iStation"
            case .file: "File"
            case .edit: "Edit"
            case .view: "View"
            case .game: "Game"
            case .console: "Console"
            case .tools: "Tools"
            case .help: "Help"
            }
        }
    }

    /// Where a shortcut acts.
    public enum Kind: Sendable, Hashable {
        /// A menu item the app writes holds it, in this menu.
        case menuItem(Menu)
        /// The system's own menu item holds it, in this menu: Settings…, which the Settings scene brings.
        case systemMenuItem(Menu)
        /// A key that acts where it applies, not a menu item: a list's arrows, a sheet's or alert's Esc,
        /// a running job's Stop.
        case inContext
    }

    /// A key, without its modifiers.
    public enum Key: Sendable, Hashable {
        /// A key that types this character: a letter, a digit, ".", ",", "/".
        case character(Character)
        /// Return.
        case `return`
        /// Escape.
        case escape
        /// Delete, the key left of the cursor.
        case delete
        /// The up and down arrows together, which move a selection.
        case upAndDownArrows

        /// The key as the design writes it: a letter in capitals, "↩", "Esc", "⌫", "↑ ↓".
        public var glyph: String {
            switch self {
            case .character(let character): String(character).uppercased()
            case .return: "↩"
            case .escape: "Esc"
            case .delete: "⌫"
            case .upAndDownArrows: "↑ ↓"
            }
        }
    }

    /// The keys held with a key.
    public struct Modifiers: OptionSet, Sendable, Hashable {
        public let rawValue: Int

        /// A set of modifiers from its bits.
        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        /// Control, ⌃.
        public static let control = Modifiers(rawValue: 1 << 0)
        /// Option, ⌥.
        public static let option = Modifiers(rawValue: 1 << 1)
        /// Shift, ⇧.
        public static let shift = Modifiers(rawValue: 1 << 2)
        /// Command, ⌘.
        public static let command = Modifiers(rawValue: 1 << 3)

        /// The modifiers as Apple's menus write them, in the order ⌃ ⌥ ⇧ ⌘.
        public var glyphs: String {
            [(Modifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
                .filter { contains($0.0) }.map(\.1).joined()
        }
    }

    /// Its name in this list, which is the member's: `addGames`.
    public let id: String
    /// The group the sheet lists it under.
    public let group: Group
    /// What it does, as the design's list says it: "Add Games…", "Show or hide the sidebar".
    public let label: String
    /// Its key.
    public let key: Key
    /// The keys held with it.
    public let modifiers: Modifiers
    /// Where it acts.
    public let kind: Kind
    /// The backlog item that brings it, which turns it on when it lands: "5d", "5h".
    public let item: String
    /// Whether its feature exists in this version, so menus bind it and the sheet lists it.
    public let isOn: Bool
    /// Whether it exists only in personal builds: the Tools pane, the debug drawer, recording a trace.
    public let isPersonal: Bool
    /// The shortcut whose key this one holds while that one's menu item isn't there, for a shortcut the
    /// design's list doesn't name: Choose BIOS File… holds Add Games…'s ⌘O until a BIOS is kept.
    public let standsInFor: String?

    /// A shortcut as the design's list gives it.
    public init(
        _ id: String, _ group: Group, _ label: String, _ key: Key, _ modifiers: Modifiers, _ kind: Kind,
        item: String, isOn: Bool, isPersonal: Bool = false, standsInFor: String? = nil
    ) {
        self.id = id
        self.group = group
        self.label = label
        self.key = key
        self.modifiers = modifiers
        self.kind = kind
        self.item = item
        self.isOn = isOn
        self.isPersonal = isPersonal
        self.standsInFor = standsInFor
    }

    /// Its keys as the design and Apple's menus write them: "⇧⌘O", "↩", "↑ ↓".
    public var glyphs: String { modifiers.glyphs + key.glyph }

    /// A tooltip naming the shortcut, as the design writes one: "Add Games (⌘O)".
    public func help(_ title: String) -> String { "\(title) (\(glyphs))" }

    /// The menu a menu item holding it sits in, its own or the system's; nil for a key in context.
    public var menu: Menu? {
        switch kind {
        case .menuItem(let menu), .systemMenuItem(let menu): menu
        case .inContext: nil
        }
    }

    /// Whether it acts in a build: it is on, and a personal build's own only in a personal build.
    public func isAvailable(inPersonalBuild personal: Bool) -> Bool {
        isOn && (!isPersonal || personal)
    }

    /// Whether it acts in this build.
    public var isAvailable: Bool { isAvailable(inPersonalBuild: Self.isPersonalBuild) }

    /// Whether this is a personal build, which has the personal build's own shortcuts.
    public static var isPersonalBuild: Bool {
        #if PERSONAL_BUILD
        true
        #else
        false
        #endif
    }

    /// The shortcuts a build has, in the design's order: the Keyboard Shortcuts sheet's list.
    public static func listed(inPersonalBuild personal: Bool = isPersonalBuild) -> [Shortcut] {
        all.filter { $0.isAvailable(inPersonalBuild: personal) }
    }
}

extension Shortcut {
    // MARK: Library

    /// Add Games… (⌘O), the File menu's; Choose BIOS File… holds its key until a BIOS is kept.
    public static let addGames = Shortcut("addGames", .library, "Add Games…", .character("o"), .command, .menuItem(.file), item: "5d", isOn: true)
    /// Add Folder… (⇧⌘O), the File menu's.
    public static let addFolder = Shortcut("addFolder", .library, "Add Folder…", .character("o"), [.shift, .command], .menuItem(.file), item: "5d", isOn: true)
    /// Search (⌘F), the Edit menu's: the Layout board names no menu for it.
    public static let search = Shortcut("search", .library, "Search", .character("f"), .command, .menuItem(.edit), item: "5d", isOn: true)
    /// All Games (⌘1), the View menu's: the Layout board names no menu for the library's places.
    public static let allGames = Shortcut("allGames", .library, "All Games", .character("1"), .command, .menuItem(.view), item: "5d", isOn: true)
    /// The PS1 filter (⌘2), with the library reading discs.
    public static let ps1 = Shortcut("ps1", .library, "PS1", .character("2"), .command, .menuItem(.view), item: "5h", isOn: false)
    /// The PS2 filter (⌘3), with the library reading discs.
    public static let ps2 = Shortcut("ps2", .library, "PS2", .character("3"), .command, .menuItem(.view), item: "5h", isOn: false)
    /// Recently Played (⌘4), the View menu's.
    public static let recentlyPlayed = Shortcut("recentlyPlayed", .library, "Recently Played", .character("4"), .command, .menuItem(.view), item: "5d", isOn: true)
    /// Memory Cards (⌘5), the Console menu's, with the memory cards pane.
    public static let memoryCards = Shortcut("memoryCards", .library, "Memory Cards", .character("5"), .command, .menuItem(.console), item: "5k", isOn: false)
    /// The BIOS (⌘6), the Console menu's.
    public static let bios = Shortcut("bios", .library, "BIOS", .character("6"), .command, .menuItem(.console), item: "5d", isOn: true)
    /// The Tools pane (⌘7), the Tools menu's first item, which brings the menu, in personal builds.
    public static let tools = Shortcut("tools", .library, "Tools (personal build)", .character("7"), .command, .menuItem(.tools), item: "5f", isOn: true, isPersonal: true)
    /// Show or hide the sidebar (⌃⌘S), the View menu's.
    public static let sidebar = Shortcut("sidebar", .library, "Show or hide the sidebar", .character("s"), [.control, .command], .menuItem(.view), item: "5d", isOn: true)
    /// Show or hide Game info (⌘I), the View menu's.
    public static let gameInfo = Shortcut("gameInfo", .library, "Show or hide game info", .character("i"), .command, .menuItem(.view), item: "5d", isOn: true)
    /// Play the selected game (↩), the Game menu's Play.
    public static let playSelectedGame = Shortcut("playSelectedGame", .library, "Play the selected game", .return, [], .menuItem(.game), item: "5d", isOn: true)
    /// Move the selection (↑ ↓): the table's own arrow keys.
    public static let moveSelection = Shortcut("moveSelection", .library, "Move the selection", .upAndDownArrows, [], .inContext, item: "5d", isOn: true)
    /// Remove from Library… (⌘⌫), the File menu's.
    public static let removeFromLibrary = Shortcut("removeFromLibrary", .library, "Remove from Library…", .delete, .command, .menuItem(.file), item: "5d", isOn: true)

    // MARK: Playing

    /// Pause or Resume (⌘P), the Game menu's.
    public static let pauseOrResume = Shortcut("pauseOrResume", .playing, "Pause or resume", .character("p"), .command, .menuItem(.game), item: "5b", isOn: true)
    /// Reset… (⌘R), the Game menu's.
    public static let reset = Shortcut("reset", .playing, "Reset…", .character("r"), .command, .menuItem(.game), item: "5b", isOn: true)
    /// Save State… (⌘S), the Game menu's, with save states.
    public static let saveState = Shortcut("saveState", .playing, "Save State…", .character("s"), .command, .menuItem(.game), item: "5l", isOn: false)
    /// Load State… (⌘L), the Game menu's, with save states.
    public static let loadState = Shortcut("loadState", .playing, "Load State…", .character("l"), .command, .menuItem(.game), item: "5l", isOn: false)
    /// Save Screenshot (⇧⌘S), the Game menu's, with the picture on screen.
    public static let saveScreenshot = Shortcut("saveScreenshot", .playing, "Save Screenshot", .character("s"), [.shift, .command], .menuItem(.game), item: "5g", isOn: false)
    /// Enter or Exit Full Screen (⌃⌘F), the View menu's, where the system puts its own.
    public static let fullScreen = Shortcut("fullScreen", .playing, "Full screen", .character("f"), [.control, .command], .menuItem(.view), item: "5b", isOn: true)
    /// The debug drawer (⌥⌘D), the Tools menu's, in personal builds.
    public static let debugDrawer = Shortcut("debugDrawer", .playing, "Debug drawer (personal build)", .character("d"), [.option, .command], .menuItem(.tools), item: "5f", isOn: true, isPersonal: true)
    /// Stop… (⌘.), the Game menu's.
    public static let stopPlaying = Shortcut("stopPlaying", .playing, "Stop playing…", .character("."), .command, .menuItem(.game), item: "5b", isOn: true)

    // MARK: Windows

    /// Settings… (⌘,), the app menu's item that the Settings scene brings.
    public static let settings = Shortcut("settings", .windows, "Settings", .character(","), .command, .systemMenuItem(.app), item: "5e", isOn: true)
    /// Acknowledgements… (⌥⌘A), the app menu's.
    public static let acknowledgements = Shortcut("acknowledgements", .windows, "Acknowledgements", .character("a"), [.option, .command], .menuItem(.app), item: "5e", isOn: true)
    /// Keyboard Shortcuts (⌘/), the Help menu's.
    public static let keyboardShortcuts = Shortcut("keyboardShortcuts", .windows, "Keyboard Shortcuts", .character("/"), .command, .menuItem(.help), item: "5e", isOn: true)
    /// Esc: a sheet's or alert's Cancel or Close, closing the macOS app's Settings and Acknowledgements
    /// windows once nothing is open over them, and leaving full screen.
    public static let closeWindow = Shortcut("closeWindow", .windows, "Close a window, sheet or alert", .escape, [], .inContext, item: "5a", isOn: true)

    // MARK: Jobs and tools

    /// Stop (⌘.), a running job's sheet's.
    public static let stopJob = Shortcut("stopJob", .jobsAndTools, "Stop the running job", .character("."), .command, .inContext, item: "5a", isOn: true)
    /// Record a Trace… (⇧⌘R), the Tools menu's, in personal builds.
    public static let recordTrace = Shortcut("recordTrace", .jobsAndTools, "Record a trace (personal build)", .character("r"), [.shift, .command], .menuItem(.tools), item: "5f", isOn: true, isPersonal: true)

    /// Every shortcut the design lists, in its groups and order (html/main.html's SHORTCUTS).
    public static let all: [Shortcut] = [
        addGames, addFolder, search, allGames, ps1, ps2, recentlyPlayed, memoryCards, bios, tools, sidebar, gameInfo,
        playSelectedGame, moveSelection, removeFromLibrary,
        pauseOrResume, reset, saveState, loadState, saveScreenshot, fullScreen, debugDrawer, stopPlaying,
        settings, acknowledgements, keyboardShortcuts, closeWindow,
        stopJob, recordTrace,
    ]

    // MARK: Not in the design's list

    /// Choose BIOS File… (⌘O), the File menu's while no BIOS is kept: Welcome's button. The design's keys
    /// give ⌘O to it until a BIOS is kept, then to Add Games…, which its list names.
    public static let chooseBIOSFile = Shortcut("chooseBIOSFile", .library, "Choose BIOS File…", .character("o"), .command, .menuItem(.file), item: "5c", isOn: true, standsInFor: "addGames")

    /// The shortcuts the menus bind that the design's list doesn't name, each standing in for one it does.
    public static let unlisted: [Shortcut] = [chooseBIOSFile]
}
