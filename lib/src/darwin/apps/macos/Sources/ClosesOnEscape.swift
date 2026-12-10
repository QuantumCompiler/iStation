// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import AppKit
import SwiftUI

/// Esc closes the window this content fills, as the design's Esc closes any open window
/// (`Shortcut.closeWindow`, "Close a window, sheet or alert"): the system's exit command, which a sheet
/// or alert open over the window takes first, since it is another window's. A `Window` scene's window
/// closes by its identifier (`dismissWindow(id:)`); the `Settings` scene's, which has none, as its close
/// button closes it, through the key window — the one Esc was pressed in.
struct ClosesOnEscape: ViewModifier {
    /// The `Window` scene's identifier; nil for the `Settings` scene's window.
    let windowID: String?
    @Environment(\.dismissWindow) private var dismissWindow

    func body(content: Content) -> some View {
        content.onExitCommand {
            if let windowID {
                dismissWindow(id: windowID)
            } else {
                NSApp.keyWindow?.performClose(nil)
            }
        }
    }
}

extension View {
    /// Closes the window this content fills on Esc: the `Window` scene `windowID` names, or with nil the
    /// `Settings` scene's (`ClosesOnEscape`).
    func closesOnEscape(windowID: String?) -> some View {
        modifier(ClosesOnEscape(windowID: windowID))
    }
}
