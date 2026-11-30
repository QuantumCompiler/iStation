// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI
import UniformTypeIdentifiers

/// The Tools pane's Compare tab, as the design's `Mac-ToolsCompare` draws it: the left and the right
/// trace, each a button naming its file that opens the system's file chooser, and Compare; then what was
/// found, its headline and symbol in its tone over `istation-run diff`'s words.
struct TraceCompareView: View {
    let compare: TraceCompareViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.space3) {
            HStack(spacing: Metrics.space2) {
                trace(.left, ToolsText.left)
                trace(.right, ToolsText.right)
                Button(ToolsText.compare) { compare.compare() }
                    .buttonStyle(SheetButtonStyle(.primary))
                    .disabled(!compare.canCompare)
            }
            if let result = compare.result {
                finding(result)
            }
        }
        .frame(maxWidth: Metrics.layout.compareWidth, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fileImporter(isPresented: choosing, allowedContentTypes: [.data]) { result in
            // A file the system couldn't hand over is as if none was chosen.
            if case .success(let url) = result { compare.pick(url) }
        }
        .fileDialogMessage(Text(compare.chooserMessage))
        .fileDialogConfirmationLabel(Text(ToolsText.chooseConfirmation))
    }

    /// A side's name, then its button, naming its trace's file.
    private func trace(_ side: TraceCompareViewModel.Side, _ name: String) -> some View {
        HStack(spacing: Metrics.space2) {
            Text(name)
                .foregroundStyle(Palette.secondaryText)
            Button { compare.choose(side) } label: {
                Text(compare.name(of: side))
                    .textStyle(.body, monospaced: true)
            }
            .buttonStyle(SheetButtonStyle(.bordered))
            .accessibilityLabel("\(name): \(compare.name(of: side))")
        }
    }

    /// What the comparison found, on its tone's fill.
    private func finding(_ result: TraceComparison) -> some View {
        VStack(alignment: .leading, spacing: Metrics.space2) {
            HStack(spacing: Metrics.space2) {
                Image(systemName: result.tone.symbol)
                    .accessibilityHidden(true)
                Text(result.headline)
                    .textStyle(.body, weight: .semibold)
            }
            .foregroundStyle(result.tone.foreground)
            Text(result.text)
                .textStyle(.caption, monospaced: true)
                .foregroundStyle(Palette.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Metrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(result.tone.fill, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
        .accessibilityElement(children: .combine)
    }

    /// Whether the file chooser shows; closing it without a file chooses nothing.
    private var choosing: Binding<Bool> {
        Binding(get: { compare.choosing != nil }, set: { if !$0 { compare.cancelChoosing() } })
    }
}

#if DEBUG
#Preview("They differ at the first record") {
    TraceCompareView(compare: PreviewTools.compare())
        .toolsPreview()
}

#Preview("They differ later") {
    TraceCompareView(compare: PreviewTools.compare(TraceComparison(verdict: .diverged(atRecord: 1_204), text: """
        first divergence at record 1204 of 3000 and 3000: registerChecksum
          left:  instruction(DataTracing.InstructionRecord(pc: 3217031752, word: 2349006848, cycles: 19753, registerChecksum: 1))
          right: instruction(DataTracing.InstructionRecord(pc: 3217031752, word: 2349006848, cycles: 19753, registerChecksum: 2))
        """)))
        .toolsPreview()
}

#Preview("Identical") {
    TraceCompareView(compare: PreviewTools.compare(PreviewTools.identical))
        .toolsPreview()
}

#Preview("They agree until the shorter ends") {
    TraceCompareView(compare: PreviewTools.compare(TraceComparison(verdict: .agreedToTheShortersEnd, text: """
        agree to the shorter's end at record 60 of 60 and 61: end of trace
          left:  —
          right: frame(DataTracing.FrameRecord(frame: 60, ramChecksum: 12, vramChecksum: 34, audioChecksum: 0))
        """)))
        .toolsPreview()
}

#Preview("Couldn’t compare") {
    TraceCompareView(compare: PreviewTools.compare(TraceComparison(verdict: .failed, text: "TraceDiff.firstDivergence(_:_:ignoringCycles:) threw TraceError.granularityMismatch")))
        .toolsPreview()
}

#Preview("Chosen") {
    TraceCompareView(compare: PreviewTools.compare(compared: false))
        .toolsPreview()
}

#Preview("Nothing chosen") {
    TraceCompareView(compare: PreviewTools.compare(chosen: false, compared: false))
        .toolsPreview()
}
#endif
#endif
#endif
