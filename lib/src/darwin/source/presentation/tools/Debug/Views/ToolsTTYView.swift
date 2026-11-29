// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

/// The Tools pane's TTY tab, as the design's `Mac-ToolsTty` draws it: everything the console printed,
/// monospaced and selectable on the screen's black, or "Nothing printed yet.", and the caption on where
/// it comes from.
struct ToolsTTYView: View {
    let tools: ToolsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.space2) {
            Text(tools.ttyText)
                .textStyle(.body, monospaced: true)
                .foregroundStyle(Palette.onScreenSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(Metrics.space3)
                .frame(minHeight: Metrics.layout.ttyMinHeight, alignment: .top)
                .background(Palette.screen, in: RoundedRectangle(cornerRadius: Metrics.radiusControl))
                .accessibilityLabel(tools.hasPrinted ? tools.ttyText : ToolsText.nothingPrinted)
            Text(ToolsText.ttyNote)
                .textStyle(.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: Metrics.layout.toolsWidth, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview("Nothing printed") {
    ToolsTTYView(tools: PreviewTools.tools(.tty))
        .toolsPreview()
}

#Preview("Printed") {
    ToolsTTYView(tools: PreviewTools.tools(.tty, tty: "Hello from a program built in code.\nThe counter reached 3.\nOK\n"))
        .toolsPreview()
}
#endif
#endif
#endif
