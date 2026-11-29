// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

/// The Tools pane's Console tab, as the design's `Mac-ToolsConsole` draws it: a line on where the
/// session stands and at which cycle, PC, EPC, HI, LO, SR, CAUSE, the cycles and the speed on raised
/// cells, then the 32 registers, four to a row; before anything has run, the line alone. The app shows
/// it while no run plays — the player holds the window then — so it shows the last run once stopped.
struct ToolsConsoleView: View {
    let tools: ToolsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.space3) {
            Text(tools.consoleNote)
                .foregroundStyle(Palette.secondaryText)
            if !tools.special.isEmpty {
                ConsoleValuesGrid(tools.special, isRaised: true)
                    .frame(maxWidth: Metrics.layout.registersWidth, alignment: .leading)
                ConsoleValuesGrid(tools.registers)
                    .frame(maxWidth: Metrics.layout.registersWidth, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview("Stopped") {
    ToolsConsoleView(tools: PreviewTools.tools(.console, state: .stopped))
        .toolsPreview()
}

#Preview("Nothing run yet") {
    ToolsConsoleView(tools: PreviewTools.nothingRun())
        .toolsPreview()
}
#endif
#endif
#endif
