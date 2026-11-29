// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if os(macOS)
import PresentationStyles
import SwiftUI

/// The Help menu as the design's Layout board gives it: Keyboard Shortcuts (⌘/), which brings the window
/// the sheet opens over to the front and opens the sheet; nothing while another sheet is open over it.
/// It takes the place of the system's Help item, since iStation has no help book.
public struct KeyboardShortcutsCommands: Commands {
    private let viewModel: KeyboardShortcutsViewModel
    private let windowID: String?
    @Environment(\.openWindow) private var openWindow

    /// The Help menu over `viewModel`, whose sheet the window `windowID` presents.
    public init(viewModel: KeyboardShortcutsViewModel, windowID: String? = nil) {
        self.viewModel = viewModel
        self.windowID = windowID
    }

    public var body: some Commands {
        CommandGroup(replacing: .help) {
            Button(ShortcutsText.title) {
                if let windowID { openWindow(id: windowID) }
                viewModel.show()
            }
            .shortcut(.keyboardShortcuts)
            .disabled(!viewModel.canShow)
        }
    }
}
#endif
