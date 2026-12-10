// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import SwiftUI

/// A choice of one of a few values, side by side, as the design draws its `.seg` in Settings and the
/// Tools pane: each segment as wide as its words — the system's segmented control makes them all as
/// wide as the widest — in a track of the control fill, the chosen one raised and set heavier. In a
/// column of settings the track spans the column, the segments at its leading end, as Settings draws it.
public struct SegmentedPicker<Value: Hashable>: View {
    private let title: String
    private let options: [Value]
    private let name: (Value) -> String
    private let fillsWidth: Bool
    @Binding private var selection: Value

    /// A picker named `title` for VoiceOver, choosing `selection` from `options`, each shown as `name`
    /// gives it; its track as wide as its segments, or as the space it is given when `fillsWidth`.
    public init(_ title: String, selection: Binding<Value>, options: [Value], fillsWidth: Bool = false, name: @escaping (Value) -> String) {
        self.title = title
        self.options = options
        self.name = name
        self.fillsWidth = fillsWidth
        _selection = selection
    }

    public var body: some View {
        // The design's track is inset 2 pt with 2 pt between segments: half a space step.
        HStack(spacing: Metrics.space1 / 2) {
            ForEach(options, id: \.self) { option in
                Segment(name: name(option), isSelected: option == selection) { selection = option }
            }
        }
        .fixedSize()
        .frame(maxWidth: fillsWidth ? .infinity : nil, alignment: .leading)
        .padding(Metrics.space1 / 2)
        .background(Palette.control, in: RoundedRectangle(cornerRadius: Metrics.radiusControl))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// One segment: its name, raised on the track while chosen.
private struct Segment: View {
    let name: String
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        // Concentric with the track: the control's corner less the track's inset, the design's 4 pt.
        let shape = RoundedRectangle(cornerRadius: Metrics.radiusControl - Metrics.space1 / 2)
        Button(action: choose) {
            Text(name)
                .textStyle(.body, weight: isSelected ? .semibold : .regular)
                .lineLimit(1)
                .foregroundStyle(Palette.text)
                // The design pads a segment 3 pt by 10 pt; the nearest steps make the control's height.
                .padding(.vertical, Metrics.space1)
                .padding(.horizontal, Metrics.space3)
                .background {
                    if isSelected {
                        // The design's 0 1 2 shadow: a quarter step down, blurred a quarter step.
                        shape.fill(Palette.raised)
                            .shadow(color: Palette.shadow, radius: Metrics.space1 / 4, y: Metrics.space1 / 4)
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
/// A picker on the window's background, as the Settings boards set it.
private struct SegmentedRow: View {
    let selection: String
    var fillsWidth = false

    var body: some View {
        SegmentedPicker("Theme", selection: .constant(selection), options: ["Match the system", "Dark", "Light", "High contrast"], fillsWidth: fillsWidth) { $0 }
            .padding(Metrics.space4)
            .background(Palette.window)
    }
}

#Preview("First chosen") {
    SegmentedRow(selection: "Match the system")
}

#Preview("Another chosen") {
    SegmentedRow(selection: "Light")
}

#Preview("Filling its column") {
    SegmentedRow(selection: "Dark", fillsWidth: true)
        .frame(width: Metrics.mac.settingsWidth)
}
#endif
