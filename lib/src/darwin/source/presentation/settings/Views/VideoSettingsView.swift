// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles
import SwiftUI

/// Settings' Video tab, as the design's `Mac-SettingsVideo` draws it: the picture's scale — Fit the window
/// or Whole multiples — and its shape — TV shape (4:3) or Square pixels — each in the design's segmented
/// control; smoothing the picture; showing the HUD's frame counter while playing; and the renderer,
/// "Software", as plain text until 6j gives a choice. The app hands the four settings to the player, which
/// draws by them as they change.
public struct VideoSettingsView: View {
    private let viewModel: SettingsViewModel

    /// The tab for `viewModel`.
    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Grid(alignment: .leading, horizontalSpacing: Metrics.space4, verticalSpacing: Metrics.space4) {
            GridRow {
                SettingsRowName(SettingsText.scale)
                SegmentedPicker(SettingsText.scale, selection: scale, options: viewModel.pictureScales, fillsWidth: true) { $0.name }
            }
            GridRow {
                SettingsRowName(SettingsText.shape)
                SegmentedPicker(SettingsText.shape, selection: shape, options: viewModel.pictureShapes, fillsWidth: true) { $0.name }
            }
            SettingsOption(SettingsText.smoothPicture, isOn: Binding(
                get: { viewModel.smoothsPicture },
                set: { viewModel.smoothPicture($0) }
            ))
            SettingsOption(SettingsText.showFrameCounter, isOn: Binding(
                get: { viewModel.showsFrameCounter },
                set: { viewModel.showFrameCounter($0) }
            ))
            GridRow {
                SettingsRowName(SettingsText.renderer)
                Text(SettingsText.software)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
        .settingsTab()
    }

    private var scale: Binding<PictureScale> {
        Binding(get: { viewModel.pictureScale }, set: { viewModel.choose($0) })
    }

    private var shape: Binding<PictureShape> {
        Binding(get: { viewModel.pictureShape }, set: { viewModel.choose($0) })
    }
}

/// A Settings option's row, as the design draws one: its name in the tab's column of names, which turns
/// it on and off as the design's label does, then its checkbox in the accent, which carries the same name
/// for VoiceOver.
struct SettingsOption: View {
    private let name: String
    private let width: CGFloat
    private let isOn: Binding<Bool>

    /// The option `name`, on while `isOn`, its name in a column `width` wide: Appearance's and Video's
    /// unless a tab gives its own.
    init(_ name: String, width: CGFloat = Metrics.layout.settingsLabelWidth, isOn: Binding<Bool>) {
        self.name = name
        self.width = width
        self.isOn = isOn
    }

    var body: some View {
        GridRow {
            SettingsRowName(name, width: width)
                .contentShape(Rectangle())
                .onTapGesture { isOn.wrappedValue.toggle() }
                .accessibilityHidden(true)
            Toggle(name, isOn: isOn)
                .labelsHidden()
                #if os(macOS)
                .toggleStyle(.checkbox)
                #endif
                .tint(Palette.accent)
        }
    }
}

#if DEBUG
#Preview("Video") {
    let settings = PreviewSettings.settings(tab: .video)
    VideoSettingsView(viewModel: settings)
        .previewed(with: settings)
}

#Preview("Video, whole multiples in square pixels") {
    let settings = PreviewSettings.videoSettings(scale: .wholeMultiples, shape: .squarePixels)
    VideoSettingsView(viewModel: settings)
        .previewed(with: settings)
}

#Preview("Video, smoothed without the frame counter") {
    let settings = PreviewSettings.videoSettings(smoothsPicture: true, showsFrameCounter: false)
    VideoSettingsView(viewModel: settings)
        .previewed(with: settings)
}
#endif
