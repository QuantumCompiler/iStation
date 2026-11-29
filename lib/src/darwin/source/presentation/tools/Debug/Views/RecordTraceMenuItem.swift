// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

/// The Tools menu's Record a Trace… (⇧⌘R), as the Layout board's MENUS has it: shows the Tools pane —
/// `show`, the library's Tools place, which the app hands in since this module can't import the library
/// — then records with the Trace tab's form (`ToolsViewModel.recordTrace()`), its job sheet over the
/// pane. On while `isActive` says the library holds the window with nothing open over it, and the form can
/// record: a BIOS kept, nothing recording.
public struct RecordTraceMenuItem: View {
    private let tools: ToolsViewModel
    private let isActive: @MainActor () -> Bool
    private let show: @MainActor () -> Void

    /// The item over `tools`, showing the pane with `show` before it records, acting while `isActive`.
    public init(tools: ToolsViewModel, isActive: @escaping @MainActor () -> Bool, show: @escaping @MainActor () -> Void) {
        self.tools = tools
        self.isActive = isActive
        self.show = show
    }

    public var body: some View {
        Button(ToolsText.recordATraceItem) {
            show()
            tools.recordTrace()
        }
        .shortcut(.recordTrace)
        .disabled(!isActive() || !tools.recorder.canRecord)
    }
}

#if DEBUG
#Preview("Record a Trace…") {
    RecordTraceMenuItem(tools: PreviewTools.tools(), isActive: { true }, show: {})
        .padding(Metrics.space4)
}
#endif
#endif
#endif
