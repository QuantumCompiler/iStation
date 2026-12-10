// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

/// The personal build's Tools pane, as the design's `Mac-ToolsConsole`, `Mac-ToolsTty`,
/// `Mac-ToolsTraceRunning`, `Mac-ToolsTraceDone`, `Mac-ToolsCompare` and `Mac-ToolsVram` draw it: the tabs
/// across the pane's top — Console, TTY, Trace, Compare, VRAM — over the tab chosen, scrolling when it is taller than the
/// pane. While it shows, it follows the player's session (`ToolsViewModel.follow()`), and a recording's
/// job sheet shows over it. The library mounts it as its Tools place; the window's title is the place's.
public struct ToolsView: View {
    private let tools: ToolsViewModel

    /// The pane for `tools`.
    public init(tools: ToolsViewModel) {
        self.tools = tools
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.space3) {
                SegmentedPicker(ToolsText.tool, selection: tab, options: ToolsViewModel.Tab.allCases, fillsWidth: true) { $0.name }
                switch tools.tab {
                case .console: ToolsConsoleView(tools: tools)
                case .tty: ToolsTTYView(tools: tools)
                case .trace: TraceRecorderView(recorder: tools.recorder)
                case .compare: TraceCompareView(compare: tools.compare)
                case .vram: ToolsVRAMView(vram: tools.vram)
                }
            }
            .textStyle(.body)
            .foregroundStyle(Palette.text)
            .padding(.vertical, Metrics.space4)
            .padding(.horizontal, Metrics.space5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.content)
        .task { await tools.follow() }
        .traceRecording(tools.recorder)
    }

    /// The tab chosen, shown through the view-model's intent.
    private var tab: Binding<ToolsViewModel.Tab> {
        Binding(get: { tools.tab }, set: { tools.show($0) })
    }
}

#if DEBUG
#Preview("Console") {
    ToolsView(tools: PreviewTools.tools())
        .frame(width: Metrics.layout.windowWidth - Metrics.layout.sidebar, height: Metrics.layout.windowHeight - Metrics.layout.toolbar)
}

#Preview("VRAM") {
    ToolsView(tools: PreviewTools.vramPane())
        .frame(width: Metrics.layout.windowWidth - Metrics.layout.sidebar, height: Metrics.layout.windowHeight - Metrics.layout.toolbar)
}

#Preview("Trace, recording") {
    let tools = PreviewTools.tools(.trace)
    ToolsView(tools: tools)
        .frame(width: Metrics.layout.windowWidth - Metrics.layout.sidebar, height: Metrics.layout.windowHeight - Metrics.layout.toolbar)
        .task { tools.recordTrace() }
}
#endif
#endif
#endif
