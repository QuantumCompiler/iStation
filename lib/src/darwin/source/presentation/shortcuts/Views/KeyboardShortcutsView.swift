// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles
import SwiftUI

/// The Keyboard Shortcuts sheet as the design's `Mac-Shortcuts` board draws it: the title, the groups in
/// two columns, each a heading over its shortcuts with their keycaps, scrolling once the list is taller
/// than the sheet allows, and Done. Done takes Return, and Esc closes the sheet too.
public struct KeyboardShortcutsView: View {
    private let viewModel: KeyboardShortcutsViewModel

    /// The sheet for `viewModel`.
    public init(viewModel: KeyboardShortcutsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Metrics.space4) {
            Text(ShortcutsText.title)
                .textStyle(.title3, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                Grid(alignment: .topLeading, horizontalSpacing: Metrics.space6, verticalSpacing: Metrics.space1) {
                    ForEach(rows.indices, id: \.self) { row in
                        GridRow {
                            ForEach(rows[row]) { section in
                                SectionView(section: section)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: Metrics.layout.shortcutsMaxHeight)
            HStack(spacing: Metrics.space2) {
                Spacer()
                Button(ShortcutsText.done) { viewModel.close() }
                    .buttonStyle(SheetButtonStyle(.primary))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .textStyle(.body)
        .foregroundStyle(Palette.text)
        .padding(Metrics.space5)
        #if os(macOS)
        .frame(width: Metrics.layout.shortcutsWidth)
        .onExitCommand { viewModel.close() }
        #endif
        .background(Palette.raised)
        .presentationBackground(Palette.raised)
    }

    /// The groups two to a row, as the design's grid of two columns sets them.
    private var rows: [[KeyboardShortcutsViewModel.Section]] {
        stride(from: 0, to: viewModel.sections.count, by: 2).map { Array(viewModel.sections[$0..<min($0 + 2, viewModel.sections.count)]) }
    }
}

/// One group: its heading, then each shortcut's label with its keycap at the row's end.
private struct SectionView: View {
    let section: KeyboardShortcutsViewModel.Section

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.space1) {
            Text(section.title)
                .textStyle(.caption, weight: .semibold)
                .foregroundStyle(Palette.secondaryText)
                // The design's heading sits 2 pt above its first row: half the smallest step.
                .padding(.bottom, Metrics.space1 / 2)
                .accessibilityAddTraits(.isHeader)
            ForEach(section.shortcuts) { shortcut in
                HStack(spacing: Metrics.space3) {
                    Text(shortcut.label)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: .zero)
                    Keycap(shortcut)
                }
                .accessibilityElement(children: .combine)
            }
        }
        // The design's 10 pt below each group takes the nearest step.
        .padding(.bottom, Metrics.space3)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

extension View {
    /// Presents the Keyboard Shortcuts sheet over this view while `viewModel` shows it; the sheet's Done,
    /// Return, Esc, or the sheet closing otherwise, close it.
    public func keyboardShortcutsSheet(_ viewModel: KeyboardShortcutsViewModel) -> some View {
        sheet(isPresented: Binding(get: { viewModel.isShowing }, set: { if !$0 { viewModel.close() } })) {
            KeyboardShortcutsView(viewModel: viewModel)
        }
    }
}

#if DEBUG
#Preview("Keyboard Shortcuts") {
    KeyboardShortcutsView(viewModel: PreviewKeyboardShortcuts.shown())
}

// The one compared with the design's `Mac-Shortcuts` board, which draws the App Store build at the
// design's target level: every shortcut the design lists less the personal build's three, 26.
#Preview("Keyboard Shortcuts, as the Mac-Shortcuts board draws it") {
    KeyboardShortcutsView(viewModel: PreviewKeyboardShortcuts.asTheBoardDrawsIt())
}

// Every key the design lists, 29: the personal build at the design's target level.
#Preview("Keyboard Shortcuts, every one the design lists") {
    KeyboardShortcutsView(viewModel: PreviewKeyboardShortcuts.shown(Shortcut.all))
}
#endif
