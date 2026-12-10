// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import SwiftUI

/// The design's disclosure: its label — "Details" in the alert, "Full notice" under an acknowledgement —
/// in the accent's text color after a turning chevron, and its content below at the full width rather
/// than indented. Closed until the person opens it; the turn follows Reduce Motion. Set it with
/// `.disclosureGroupStyle(DetailsDisclosureStyle())`.
public struct DetailsDisclosureStyle: DisclosureGroupStyle {
    /// The design's disclosure.
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        DetailsDisclosure(configuration: configuration)
    }
}

private struct DetailsDisclosure: View {
    let configuration: DisclosureGroupStyleConfiguration
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.space2) {
            Button {
                withAnimation(Motion.animation(Motion.base, reduceMotion: reduceMotion)) {
                    configuration.isExpanded.toggle()
                }
            } label: {
                HStack(spacing: Metrics.space1) {
                    Image(systemName: Symbols.forward)
                        .imageScale(.small)
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                    configuration.label
                }
                .textStyle(.callout)
                .foregroundStyle(Palette.accentText)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "Shown" : "Hidden")
            if configuration.isExpanded {
                configuration.content
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Exact text — a call, an error, a tool's report, a licence's notice — as the design shows it:
/// monospaced, wrapped and selectable, on the content's fill inside a hairline edge, and always whole: it
/// lifts any line limit set around it, which would otherwise reach its text through the environment. The
/// alert's Details, the job sheet's output and each acknowledgement's full notice; on a pane, whose own
/// fill is the content's, the raised fill instead, as the Tools pane's command is drawn.
public struct CodeBlock: View {
    private let text: String
    private let background: Color

    /// A block showing `text` as it is, on `background`: the content's fill, unless it sits on that fill.
    public init(_ text: String, background: Color = Palette.content) {
        self.text = text
        self.background = background
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.radiusControl)
        Text(text)
            .lineLimit(nil)
            .textStyle(.caption, monospaced: true)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Metrics.space2)
            .padding(.horizontal, Metrics.space3)
            .foregroundStyle(Palette.text)
            .background(background, in: shape)
            .overlay(shape.strokeBorder(Palette.separator))
    }
}

#if DEBUG
#Preview("Disclosure closed") {
    DisclosureGroup {
        CodeBlock("PS1Console.powerOn(bios:) with my-console-bios.bin (524,288 bytes)")
    } label: {
        Text("Details")
    }
    .disclosureGroupStyle(DetailsDisclosureStyle())
    .padding(Metrics.space5)
    .frame(width: Metrics.layout.alertWidth)
    .background(Palette.raised)
}

#Preview("Code on a pane") {
    CodeBlock(#".build/release/istation-run run --bios "$HOME/Documents/Console/my-console-bios.bin" --frames 60"#, background: Palette.raised)
        .padding(Metrics.space5)
        .frame(width: Metrics.layout.alertWidth)
        .background(Palette.content)
}

#Preview("Disclosure open") {
    DisclosureGroup(isExpanded: .constant(true)) {
        CodeBlock("MIT License\n\nCopyright (c) 2026 iStation contributors")
    } label: {
        Text("Full notice")
    }
    .disclosureGroupStyle(DetailsDisclosureStyle())
    .padding(Metrics.space5)
    .frame(width: Metrics.layout.alertWidth)
    .background(Palette.window)
}
#endif
