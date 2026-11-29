// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if os(macOS)
import PresentationStyles
import SwiftUI

/// The first run's and the BIOS's menu items, as the design's menus give them today: in the File
/// menu, in New's place, Choose BIOS File… (⌘O, `Shortcut.chooseBIOSFile`) while no BIOS is kept —
/// Welcome's button, whose key the library's Add Games… takes over once one is; and the Console menu,
/// opening with Run the BIOS, while a BIOS is kept, nothing plays and neither the check's chooser nor its
/// sheet is open, then what the app adds (the library's BIOS, ⌘6). Both do nothing under the check's
/// sheet, or anything else `isPlaying` hears of, as the design's keys do under any sheet.
public struct BIOSCommands<ConsoleItems: View>: Commands {
    private let check: BIOSCheckViewModel
    private let pane: BIOSPaneViewModel
    private let isPlaying: @MainActor () -> Bool
    private let consoleItems: ConsoleItems

    /// The menu items over `check` and `pane`; `isPlaying` says whether a run plays, or anything else
    /// holds the window or is open over it, when Run the BIOS and Choose BIOS File… give way;
    /// `consoleItems` follow Run the BIOS in the Console menu.
    public init(
        check: BIOSCheckViewModel, pane: BIOSPaneViewModel, isPlaying: @escaping @MainActor () -> Bool,
        @ViewBuilder consoleItems: () -> ConsoleItems
    ) {
        self.check = check
        self.pane = pane
        self.isPlaying = isPlaying
        self.consoleItems = consoleItems()
    }

    public var body: some Commands {
        CommandGroup(replacing: .newItem) {
            if !pane.hasBIOS {
                Button(BIOSText.chooseBIOSFile) { check.chooseFile() }
                    .shortcut(.chooseBIOSFile)
                    .disabled(!check.canChooseFile || isPlaying())
            }
        }
        CommandMenu(Shortcut.Menu.console.title) {
            Button(BIOSText.runTheBIOS) { pane.runBIOS() }
                .disabled(!pane.canRun || isPlaying() || check.isShowingJob || check.isChoosingFile)
            consoleItems
        }
    }
}

extension BIOSCommands where ConsoleItems == EmptyView {
    /// The menu items over `check` and `pane`, the Console menu holding Run the BIOS alone.
    public init(check: BIOSCheckViewModel, pane: BIOSPaneViewModel, isPlaying: @escaping @MainActor () -> Bool) {
        self.init(check: check, pane: pane, isPlaying: isPlaying) { EmptyView() }
    }
}
#endif
