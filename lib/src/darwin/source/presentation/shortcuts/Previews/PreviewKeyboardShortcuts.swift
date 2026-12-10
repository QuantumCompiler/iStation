// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if DEBUG
import PresentationStyles

/// The previews' Keyboard Shortcuts sheets, each reached through the view-model's initializer and its
/// intents (ADR 0021 §3).
@MainActor
enum PreviewKeyboardShortcuts {
    /// The sheet, shown, listing `shortcuts`: this build's unless others are given. `Shortcut.all` lists
    /// every one the design lists, 29: the personal build at the design's target level.
    static func shown(_ shortcuts: [Shortcut] = Shortcut.listed()) -> KeyboardShortcutsViewModel {
        let viewModel = KeyboardShortcutsViewModel(shortcuts: shortcuts)
        viewModel.show()
        return viewModel
    }

    /// The sheet as the design's `Mac-Shortcuts` board draws it, the one compared with that board: the
    /// App Store build at the design's target level — every shortcut the design lists less the personal
    /// build's three (Tools ⌘7, the debug drawer ⌥⌘D, Record a trace ⇧⌘R), 26, the ones still to come
    /// included.
    static func asTheBoardDrawsIt() -> KeyboardShortcutsViewModel {
        shown(Shortcut.all.filter { !$0.isPersonal })
    }
}
#endif
