// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles
import SwiftUI

/// Settings' Appearance tab, as the design's `Mac-SettingsAppearance` draws it: the theme — Match the
/// system, Dark, Light or High contrast — and the text size, each in the design's segmented control; a
/// note that motion follows the system's Reduce Motion; and a sample row of the library drawn in the
/// theme and size chosen, so a change shows at once.
public struct AppearanceSettingsView: View {
    private let viewModel: SettingsViewModel

    /// The tab for `viewModel`.
    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Grid(alignment: .leading, horizontalSpacing: Metrics.space4, verticalSpacing: Metrics.space4) {
            GridRow {
                SettingsRowName(SettingsText.theme)
                SegmentedPicker(SettingsText.theme, selection: theme, options: viewModel.themes, fillsWidth: true) { $0.name }
            }
            GridRow {
                SettingsRowName(SettingsText.textSize)
                SegmentedPicker(SettingsText.textSize, selection: textSize, options: viewModel.textSizes, fillsWidth: true) { $0.name }
            }
            GridRow {
                SettingsRowName(SettingsText.motion)
                Text(SettingsText.motionFollowsTheSystem)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    // The column's whole width, so the Grid measures the note's height as it draws it:
                    // one line where it fits, not the two of a narrower guess.
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            GridRow {
                SettingsRowName(SettingsText.preview)
                SampleRow()
            }
        }
        .settingsTab()
    }

    private var theme: Binding<Theme> {
        Binding(get: { viewModel.theme }, set: { viewModel.choose($0) })
    }

    private var textSize: Binding<TextSize> {
        Binding(get: { viewModel.textSize }, set: { viewModel.choose($0) })
    }
}

/// The preview row: one game of the library as the list draws it — its state, name and serial, and Play
/// — drawn in the theme and at the text size chosen. It is a picture of a row, so its Play does nothing
/// and takes no click or focus.
private struct SampleRow: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.radiusCard)
        HStack(spacing: Metrics.space3) {
            Chip(SettingsText.previewState, tone: .ok)
            Text(SettingsText.previewName)
                .textStyle(.body, weight: .semibold)
                .lineLimit(1)
            Text(SettingsText.previewSerial)
                .textStyle(.caption, monospaced: true)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button(SettingsText.play) {}
                .buttonStyle(SheetButtonStyle(.primary))
                .allowsHitTesting(false)
                .focusable(false)
        }
        .padding(Metrics.space3)
        .background(Palette.content, in: shape)
        .overlay(shape.strokeBorder(Palette.separator))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([SettingsText.previewState, SettingsText.previewName, SettingsText.previewSerial].joined(separator: ", "))
    }
}

/// A row's name in a Settings tab's column of names, at the tab's width for it.
struct SettingsRowName: View {
    private let name: String
    private let width: CGFloat

    /// The name `name`, in a column `width` wide: Appearance's unless a tab gives its own.
    init(_ name: String, width: CGFloat = Metrics.layout.settingsLabelWidth) {
        self.name = name
        self.width = width
    }

    var body: some View {
        Text(name)
            .frame(width: width, alignment: .leading)
    }
}

extension View {
    /// A Settings tab's content as the design lays it out: the body text style in the palette's text
    /// color, inset from the window's edges, the window's width, on the window's background.
    func settingsTab() -> some View {
        self
            .textStyle(.body)
            .foregroundStyle(Palette.text)
            // The design insets the tab 20 pt by 28; 28, off the scale halfway between two steps, takes
            // the smaller, and the rows' 14 pt gaps take the nearest, space4, as `styles` rules.
            .padding(.vertical, Metrics.space5)
            .padding(.horizontal, Metrics.space6)
            .frame(width: Metrics.layout.settingsWidth, alignment: .topLeading)
            .background(Palette.window)
    }
}

#if DEBUG
#Preview("Appearance") {
    let settings = PreviewSettings.settings()
    AppearanceSettingsView(viewModel: settings)
        .previewed(with: settings)
}

#Preview("Appearance, Dark chosen") {
    let settings = PreviewSettings.settings(theme: .dark)
    AppearanceSettingsView(viewModel: settings)
        .previewed(with: settings)
}

#Preview("Appearance, Light chosen at Large") {
    let settings = PreviewSettings.settings(theme: .light, textSize: .large)
    AppearanceSettingsView(viewModel: settings)
        .previewed(with: settings)
}

#Preview("Appearance, High contrast chosen at Extra large") {
    // Drawn dark, as High contrast asks; the palette draws high contrast under the canvas's Increased
    // Contrast variant.
    let settings = PreviewSettings.settings(theme: .highContrast, textSize: .extraLarge)
    AppearanceSettingsView(viewModel: settings)
        .previewed(with: settings)
}
#endif
