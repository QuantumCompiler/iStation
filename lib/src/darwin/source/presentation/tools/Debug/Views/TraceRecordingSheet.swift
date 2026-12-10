// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

extension View {
    /// A trace recording's job sheet over this view while `recorder` has one to show. The Tools pane
    /// presents it, so a recording started from the menu's Record a Trace… shows wherever the pane is.
    public func traceRecording(_ recorder: TraceRecorderViewModel) -> some View {
        sheet(isPresented: Binding(get: { recorder.isShowingJob }, set: { if !$0 { recorder.dismiss() } })) {
            TraceRecordingSheet(recorder: recorder)
        }
    }
}

/// A recording's job sheet, as the design's `Mac-ToolsTraceRunning` draws it: power on with the BIOS,
/// run the frames, finish the trace files, the frames recorded under the bar and Stop; then the report
/// and Done, or why it stopped — a trace can't be resumed, so its files are deleted — or failed, with
/// Close and Record Again. `PresentedJobSheet` over the recorder's `JobPresentation`, each button
/// handed back to it.
struct TraceRecordingSheet: View {
    let recorder: TraceRecorderViewModel

    var body: some View {
        PresentedJobSheet(recorder.job) { recorder.perform($0) }
    }
}

#if DEBUG
#Preview("Powering on") {
    TraceRecordingSheet(recorder: PreviewTools.poweringOn())
}

#Preview("Recording") {
    TraceRecordingSheet(recorder: PreviewTools.recording())
}

#Preview("Done") {
    TraceRecordingSheet(recorder: PreviewTools.done())
}

#Preview("Stopped") {
    TraceRecordingSheet(recorder: PreviewTools.stopped())
}

#Preview("Failed") {
    TraceRecordingSheet(recorder: PreviewTools.failed())
}
#endif
#endif
#endif
