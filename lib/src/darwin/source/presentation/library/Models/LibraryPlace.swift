// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles

/// A place in the library window's sidebar, as the design's Today level draws it: under Library, All
/// Games (⌘1) and Recently Played (⌘4); under Console, the BIOS (⌘6). The PS1 and PS2 filters (⌘2, ⌘3)
/// come with 5h, Memory Cards (⌘5) with 5k, and the personal build's Tools (⌘7) with 5f.
public enum LibraryPlace: String, Sendable, CaseIterable, Identifiable {
    /// Every game the library keeps.
    case allGames
    /// The games played, the most recent first.
    case recentlyPlayed
    /// The BIOS pane: the BIOS the library keeps.
    case bios

    /// A heading the sidebar lists its places under.
    public enum Section: String, Sendable, CaseIterable, Identifiable {
        /// The games: All Games and Recently Played.
        case library
        /// The console's own files: the BIOS.
        case console

        /// The heading's title: "Library", "Console".
        public var title: String {
            switch self {
            case .library: "Library"
            case .console: "Console"
            }
        }

        /// The places under it, in the sidebar's order.
        public var places: [LibraryPlace] {
            LibraryPlace.allCases.filter { $0.section == self }
        }

        /// The section itself.
        public var id: Self { self }
    }

    /// The place itself.
    public var id: Self { self }

    /// The heading it sits under.
    public var section: Section {
        switch self {
        case .allGames, .recentlyPlayed: .library
        case .bios: .console
        }
    }

    /// Its name in the sidebar, and the window's title while it shows: "All Games".
    public var title: String {
        switch self {
        case .allGames: "All Games"
        case .recentlyPlayed: "Recently Played"
        case .bios: "BIOS"
        }
    }

    /// The SF Symbol beside its name.
    public var symbol: String {
        switch self {
        case .allGames: Symbols.allGames
        case .recentlyPlayed: Symbols.recentlyPlayed
        case .bios: Symbols.bios
        }
    }

    /// Its shortcut from the design's list, ⌘ and the digit the design numbers every place it will have
    /// with: ⌘1, ⌘4 and ⌘6. `LibraryMenuItem.place` binds it, once for each place in the menus.
    public var shortcut: Shortcut {
        switch self {
        case .allGames: .allGames
        case .recentlyPlayed: .recentlyPlayed
        case .bios: .bios
        }
    }

    /// Its tooltip, naming its shortcut: "All Games (⌘1)".
    public var help: String { shortcut.help(title) }

    /// Whether it lists games, so the table, the grid, search and Game info show.
    public var listsGames: Bool { self != .bios }
}
