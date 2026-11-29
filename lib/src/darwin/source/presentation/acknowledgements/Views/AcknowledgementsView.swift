// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles
import SwiftUI

/// The acknowledgements screen as the design's `Mac-Acknowledgements` board draws it: each notice the app
/// carries — its name, its licence in a chip, its copyright line, a link to its source that says it
/// opens the browser, and the notice itself in full under its disclosure, as ADR 0014 §4 asks — then
/// which notices iStation's code keeps; or that there are none yet. On macOS it is a window's content,
/// on iOS a sheet's.
public struct AcknowledgementsView: View {
    private let viewModel: AcknowledgementsViewModel

    /// The screen for `viewModel`.
    public init(viewModel: AcknowledgementsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Group {
            switch viewModel.state {
            case .empty:
                ContentUnavailableView {
                    Label(AcknowledgementsText.title, systemImage: Symbols.acknowledgements)
                } description: {
                    Text(viewModel.emptyMessage)
                }
            case .listed:
                ScrollView {
                    VStack(alignment: .leading, spacing: Metrics.space3) {
                        ForEach(viewModel.entries) { entry in
                            AcknowledgementRow(entry: entry, showsNotice: Binding(
                                get: { viewModel.showsNotice(of: entry) },
                                set: { viewModel.showNotice(of: entry, $0) }
                            ))
                        }
                        Text(AcknowledgementsText.footnote)
                            .textStyle(.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // The design's 12 by 18 pt inset: 18 sits between two steps and takes the smaller.
                    .padding(.vertical, Metrics.space3)
                    .padding(.horizontal, Metrics.space4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .textStyle(.body)
        .foregroundStyle(Palette.text)
        #if os(macOS)
        .frame(idealWidth: Metrics.layout.acknowledgementsWidth, maxWidth: .infinity, maxHeight: .infinity)
        #endif
        .background(Palette.window)
        .navigationTitle(AcknowledgementsText.title)
    }
}

/// One notice: its name beside its licence, its copyright line, the link to its source, and the notice
/// in full under the design's disclosure, closed until opened, over the line that parts it from the next.
private struct AcknowledgementRow: View {
    let entry: Acknowledgement
    @Binding var showsNotice: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.space3) {
            // The design sets a notice's lines 3 pt apart: the smallest step.
            VStack(alignment: .leading, spacing: Metrics.space1) {
                HStack(spacing: Metrics.space2) {
                    Text(entry.name)
                        .textStyle(.headline, weight: .semibold)
                    Chip(entry.licence)
                }
                if let copyright = entry.copyright {
                    Text(copyright)
                        .foregroundStyle(Palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Link(destination: entry.source) {
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.space1) {
                        Text(AcknowledgementsText.viewTheSource)
                        Text(AcknowledgementsText.opensInYourBrowser)
                            .textStyle(.caption)
                    }
                    .foregroundStyle(Palette.accentText)
                    // The design's link is underlined, as a browser draws one.
                    .underline()
                }
                .tint(Palette.accentText)
                .accessibilityLabel("\(AcknowledgementsText.viewTheSource) of \(entry.name), \(AcknowledgementsText.opensInYourBrowser)")
                // Every notice the app carries is on the screen (ADR 0014 §4): the list's text, whole.
                DisclosureGroup(isExpanded: $showsNotice) {
                    CodeBlock(entry.notice)
                } label: {
                    Text(AcknowledgementsText.fullNotice)
                        .accessibilityLabel("\(AcknowledgementsText.fullNotice) of \(entry.name)")
                }
                .disclosureGroupStyle(DetailsDisclosureStyle())
            }
            Divider()
                .overlay(Palette.separator)
        }
    }
}

#if DEBUG
#Preview("Empty") {
    AcknowledgementsView(viewModel: PreviewAcknowledgements.empty())
}

#Preview("Listed") {
    AcknowledgementsView(viewModel: PreviewAcknowledgements.listed())
}

#Preview("Listed, as the Mac app carries them") {
    AcknowledgementsView(viewModel: PreviewAcknowledgements.mac())
}

#Preview("Listed, a notice shown in full") {
    AcknowledgementsView(viewModel: PreviewAcknowledgements.noticeShown())
}
#endif
