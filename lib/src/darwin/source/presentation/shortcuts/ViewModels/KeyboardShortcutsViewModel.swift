// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Observation
import PresentationStyles

/// The Keyboard Shortcuts sheet (⌘/, from the Help menu): every shortcut this build has, in the design's
/// groups and order, from the same list the menus bind their keys from (`Shortcut`), so the sheet can't
/// name a key the menus don't answer. A shortcut whose feature comes later is left out until its item
/// turns it on, and a personal build's own is listed only in a personal build.
@MainActor
@Observable
public final class KeyboardShortcutsViewModel {
    /// One group of the sheet: its heading and its shortcuts, in the design's order.
    public struct Section: Identifiable, Equatable, Sendable {
        /// The group.
        public let group: Shortcut.Group
        /// Its shortcuts, in the design's order.
        public let shortcuts: [Shortcut]

        /// The group's heading: "Library", "Jobs and tools".
        public var title: String { group.title }

        /// The group itself.
        public var id: Shortcut.Group { group }
    }

    /// The sheet's groups, each with the shortcuts it lists; a group with none is left out.
    public let sections: [Section]
    /// Whether the sheet shows.
    public private(set) var isShowing = false
    private let isCovered: @MainActor () -> Bool

    /// The sheet listing `shortcuts` — this build's, as `Shortcut.listed()` gives them, unless a preview
    /// asks for others — in the design's groups. While `isCovered` says another sheet, chooser or alert
    /// is open over the window, the sheet doesn't open over it, as the design's keys do nothing under a
    /// sheet.
    public init(shortcuts: [Shortcut] = Shortcut.listed(), isCovered: @escaping @MainActor () -> Bool = { false }) {
        sections = Shortcut.Group.allCases.compactMap { group in
            let listed = shortcuts.filter { $0.group == group }
            return listed.isEmpty ? nil : Section(group: group, shortcuts: listed)
        }
        self.isCovered = isCovered
    }

    /// Whether the sheet can open now: it isn't showing, and nothing else is open over the window.
    public var canShow: Bool { !isShowing && !isCovered() }

    /// Opens the sheet: the Help menu's Keyboard Shortcuts, ⌘/. Nothing while it can't.
    public func show() {
        guard canShow else { return }
        isShowing = true
    }

    /// Closes the sheet: Done, Return or Esc.
    public func close() {
        isShowing = false
    }
}
