// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

/// The Tools pane's Trace tab, as the design's `Mac-ToolsTraceDone` draws it: the form mirroring
/// `istation-run run`'s options — frames, the instruction trace and its full-state interval, the frame
/// trace, the frame to start at — where it saves and Record; beside it, or below it when the pane is
/// narrow, the same run from Terminal, the frame trace's own command (`istation-run frames`) and the
/// last recording's report. The recording's sheet is
/// `traceRecording(_:)`'s, which the pane presents.
struct TraceRecorderView: View {
    let recorder: TraceRecorderViewModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Metrics.space6) {
                form
                    .fixedSize(horizontal: true, vertical: false)
                command
                    .frame(minWidth: Metrics.layout.traceCommandMinWidth, idealWidth: Metrics.layout.traceCommandMinWidth, maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: Metrics.space6) {
                form
                command
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The form

    private var form: some View {
        Grid(alignment: .leading, horizontalSpacing: Metrics.space3, verticalSpacing: Metrics.space2) {
            GridRow {
                name(ToolsText.frames)
                NumberField(ToolsText.frames, value: recorder.options.frames) { recorder.setFrames($0) }
            }
            GridRow {
                name(ToolsText.instructionTrace)
                checkbox(ToolsText.instructionTrace, file: TraceOptions.instructionTraceName, isOn: Binding(
                    get: { recorder.options.recordsInstructions }, set: { recorder.setRecordsInstructions($0) }
                ))
            }
            GridRow {
                name(ToolsText.fullStateEvery)
                HStack(spacing: Metrics.space2) {
                    NumberField(ToolsText.fullStateEvery, value: recorder.options.fullStateInterval) { recorder.setFullStateInterval($0) }
                    Text(ToolsText.instructions)
                        .foregroundStyle(Palette.secondaryText)
                }
            }
            GridRow {
                name(ToolsText.frameTrace)
                checkbox(ToolsText.frameTrace, file: TraceOptions.frameTraceName, isOn: Binding(
                    get: { recorder.options.recordsFrames }, set: { recorder.setRecordsFrames($0) }
                ))
            }
            GridRow {
                name(ToolsText.startAtFrame)
                NumberField(ToolsText.startAtFrame, value: recorder.options.traceFrom) { recorder.setTraceFrom($0) }
            }
            GridRow {
                name(ToolsText.savesTo)
                    .foregroundStyle(Palette.secondaryText)
                // Wrapped within the form's least width, never widening it: a folder's path can be long.
                Text(recorder.folderShown)
                    .textStyle(.caption, monospaced: true)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: Metrics.layout.traceFormMinWidth - Metrics.layout.traceLabelWidth - Metrics.space3, alignment: .leading)
            }
            GridRow {
                Color.clear
                    .gridCellUnsizedAxes([.horizontal, .vertical])
                Button(ToolsText.record) { recorder.record() }
                    .buttonStyle(SheetButtonStyle(.primary))
                    .disabled(!recorder.canRecord)
                    .help(ToolsText.recordHelp)
            }
        }
        .frame(minWidth: Metrics.layout.traceFormMinWidth, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ToolsText.recordATrace)
    }

    /// A row's name, in the form's column of names.
    private func name(_ text: String) -> some View {
        Text(text)
            .frame(width: Metrics.layout.traceLabelWidth, alignment: .leading)
    }

    /// A trace's checkbox in the accent, carrying its row's name for VoiceOver, then its file's name.
    private func checkbox(_ title: String, file: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: Metrics.space2) {
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.checkbox)
                .tint(Palette.accent)
            Text(file)
                .textStyle(.caption, monospaced: true)
                .foregroundStyle(Palette.secondaryText)
        }
    }

    // MARK: The command and the last recording

    private var command: some View {
        VStack(alignment: .leading, spacing: Metrics.space2) {
            if let command = recorder.command {
                heading(ToolsText.theSameRun)
                CodeBlock(command, background: Palette.raised)
            }
            if let frames = recorder.framesCommand {
                heading(ToolsText.framesSideBySide)
                CodeBlock(frames, background: Palette.raised)
            }
            if let last = recorder.lastRecording {
                heading(ToolsText.lastRecording)
                Text(last)
                    .textStyle(.caption, monospaced: true)
                    .foregroundStyle(Tone.ok.foreground)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Metrics.space2)
                    .padding(.horizontal, Metrics.space3)
                    .background(Tone.ok.fill, in: RoundedRectangle(cornerRadius: Metrics.radiusControl))
            }
        }
    }

    /// A heading over the command and the report.
    private func heading(_ text: String) -> some View {
        Text(text)
            .textStyle(.caption, weight: .semibold)
            .foregroundStyle(Palette.secondaryText)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One of the form's number fields: a whole number, monospaced, in the design's field, which hands what
/// the person types to `set` — a view-model's intent, which keeps it at least 0.
private struct NumberField: View {
    let title: String
    let value: Int
    let set: (Int) -> Void

    init(_ title: String, value: Int, set: @escaping (Int) -> Void) {
        self.title = title
        self.value = value
        self.set = set
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.radiusControl)
        TextField(title, value: Binding(get: { value }, set: { set($0) }), format: IntegerFormatStyle<Int>.number.grouping(.never))
            .textFieldStyle(.plain)
            .labelsHidden()
            .textStyle(.body, monospaced: true)
            .padding(.horizontal, Metrics.space2)
            .frame(width: Metrics.layout.traceFieldWidth, height: Metrics.layout.control)
            .background(Palette.content, in: shape)
            .overlay(shape.strokeBorder(Palette.controlBorder))
            .accessibilityLabel(title)
    }
}

#if DEBUG
#Preview("Form") {
    TraceRecorderView(recorder: PreviewTools.recorder())
        .toolsPreview()
}

#Preview("Last recording") {
    TraceRecorderView(recorder: PreviewTools.lastRecording())
        .toolsPreview()
}

#Preview("No BIOS kept") {
    TraceRecorderView(recorder: PreviewTools.recorder(bios: nil))
        .toolsPreview()
}

#Preview("Narrow") {
    TraceRecorderView(recorder: PreviewTools.lastRecording())
        .padding(Metrics.space5)
        .frame(width: Metrics.layout.windowMinWidth - Metrics.layout.sidebar)
        .background(Palette.content)
}
#endif
#endif
#endif
