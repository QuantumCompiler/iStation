// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import SwiftUI

extension Shortcut {
    /// The shortcut as SwiftUI writes it, whether or not this build binds it; nil for keys SwiftUI can't
    /// bind as one shortcut, the arrows that move a selection, which the table answers itself. Esc is the
    /// Escape key with no modifiers, which SwiftUI's `.cancelAction` equals (measured), so a sheet's or
    /// alert's Cancel binds it as it did.
    public var keyEquivalent: KeyboardShortcut? {
        let key: KeyEquivalent
        switch self.key {
        case .character(let character): key = KeyEquivalent(character)
        case .return: key = .return
        case .escape: key = .escape
        case .delete: key = .delete
        case .upAndDownArrows: return nil
        }
        var modifiers: EventModifiers = []
        if self.modifiers.contains(.control) { modifiers.insert(.control) }
        if self.modifiers.contains(.option) { modifiers.insert(.option) }
        if self.modifiers.contains(.shift) { modifiers.insert(.shift) }
        if self.modifiers.contains(.command) { modifiers.insert(.command) }
        return KeyboardShortcut(key, modifiers: modifiers)
    }

    /// The shortcut a button or menu item binds in this build: its key while it is available, and none
    /// while its feature doesn't exist yet or it is a personal build's own in an App Store build.
    public var keyboardShortcut: KeyboardShortcut? {
        isAvailable ? keyEquivalent : nil
    }
}

extension View {
    /// Binds one of the design's shortcuts to this button or menu item while this build has it; nil, or a
    /// shortcut still off, binds nothing. Every key the apps bind comes from `Shortcut` this way, so the
    /// menus and the Keyboard Shortcuts sheet can't disagree; a sheet's or alert's default button alone
    /// takes SwiftUI's `.defaultAction`, the system's Return, which the design's list doesn't name.
    public func shortcut(_ shortcut: Shortcut?) -> some View {
        keyboardShortcut(shortcut?.keyboardShortcut)
    }
}
