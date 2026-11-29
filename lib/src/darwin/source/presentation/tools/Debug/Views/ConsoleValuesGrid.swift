// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

/// Named values in a grid, as the design's Console tab and debug drawer draw them (`Mac-ToolsConsole`,
/// `Mac-PlayerDebug`): each one's name, muted, at its leading edge and its value at its trailing edge,
/// both monospaced — on a raised cell for PC, EPC, HI, LO, SR, CAUSE, the cycles and the speed, plain
/// for the registers, a zero drawn muted. Values come from `ToolsViewModel`'s `special` and `registers`.
public struct ConsoleValuesGrid: View {
    private let values: [ConsoleValue]
    private let columns: Int
    private let isRaised: Bool
    private let style: Typography.Style

    /// A grid of `values` in `columns` columns — the pane's four, the drawer's two — each on a raised cell
    /// when `isRaised`, its text in `style`: the pane's body, or the drawer's caption, as the design's
    /// drawer writes its values (`mono cap`) so two columns fit its 300 points.
    public init(_ values: [ConsoleValue], columns: Int = 4, isRaised: Bool = false, style: Typography.Style = .body) {
        self.values = values
        self.columns = columns
        self.isRaised = isRaised
        self.style = style
    }

    public var body: some View {
        // A Grid, not a lazy one, so a row's cells stretch to its tallest, as the design's grid does when
        // the speed wraps.
        let columns = max(self.columns, 1)
        Grid(alignment: .topLeading, horizontalSpacing: isCompact ? Metrics.space2 : Metrics.space4, verticalSpacing: Metrics.space1) {
            ForEach(Array(stride(from: 0, to: values.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(values[start..<min(start + columns, values.count)]) { value in
                        cell(value)
                    }
                }
            }
        }
    }

    /// Whether the grid is the drawer's, in a smaller style than the pane's body: its gaps a step smaller
    /// and its cells unpadded, as the design's drawer sets its values (`gap: 4px 10px`, 6 between a name
    /// and its value, no inset).
    private var isCompact: Bool { style != .body }

    private func cell(_ value: ConsoleValue) -> some View {
        // The design's pane cells pad 3 by 8 pt with a 4 pt corner: the nearest step, and the control's
        // corner less half a step, as the segmented picker's is; its drawer's cells aren't padded. The gap
        // between name and value is the spacer's alone, so a value has all the room its cell leaves.
        // Each piece — the name, the value, its unit — is one line, never broken inside: the cell takes
        // the first of these its width holds (rendered at the drawer's 300 points at every text size,
        // 2026-11-28: one wrapping Text broke "instructions/s" at Large and Extra large, and the unit
        // scaled to fit beside its name would have drawn it smaller at Extra large than at Medium).
        ViewThatFits(in: .horizontal) {
            // The value and its unit on one line beside the name.
            HStack(alignment: .firstTextBaseline, spacing: .zero) {
                name(value)
                gap
                pieces(value, stacked: false)
            }
            // The unit under its figure, beside the name: the design's speed at Medium in the drawer and
            // the pane.
            HStack(alignment: .firstTextBaseline, spacing: .zero) {
                name(value)
                gap
                pieces(value, stacked: true)
            }
            // The value under its name, its unit under its figure; scaled down a little at most where even
            // that is too wide, never broken.
            VStack(alignment: .leading, spacing: .zero) {
                name(value)
                pieces(value, stacked: true)
                    .minimumScaleFactor(Self.leastScale)
            }
        }
        .textStyle(style, monospaced: true)
        .padding(.vertical, isCompact ? .zero : Metrics.space1)
        .padding(.horizontal, isCompact ? .zero : Metrics.space2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(isRaised ? Palette.raised : .clear, in: RoundedRectangle(cornerRadius: Metrics.radiusControl - Metrics.space1 / 2))
        .accessibilityElement(children: .combine)
    }

    /// How far the last arrangement may shrink a value too wide for its cell even under its name: a
    /// little, so it stays near the size the setting asks for, then cut short rather than broken.
    private static let leastScale: CGFloat = 0.85

    /// The value's name, muted, whole.
    private func name(_ value: ConsoleValue) -> some View {
        Text(value.name)
            .foregroundStyle(Palette.secondaryText)
            .lineLimit(1)
            .fixedSize()
    }

    /// The room between a name and the value beside it, as the design's drawer and pane set it.
    private var gap: some View {
        Spacer(minLength: isCompact ? Metrics.space1 : Metrics.space2)
    }

    /// The value and its unit, each one line: together, or the unit under the value at its leading edge,
    /// as the design's wrapped speed sets it.
    private func pieces(_ value: ConsoleValue, stacked: Bool) -> some View {
        Group {
            if stacked, let unit = value.unit {
                VStack(alignment: .leading, spacing: .zero) {
                    Text(value.value)
                        .lineLimit(1)
                    Text(unit)
                        .lineLimit(1)
                }
            } else {
                Text(value.text)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(value.isZero ? Palette.secondaryText : Palette.text)
        // Its whole height, always: only a width too narrow may scale it.
        .fixedSize(horizontal: false, vertical: true)
    }
}

#if DEBUG
#Preview("Special values") {
    ConsoleValuesGrid(PreviewTools.tools().special, isRaised: true)
        .padding(Metrics.space5)
        .frame(width: Metrics.layout.registersWidth)
        .background(Palette.content)
}

#Preview("Registers") {
    ConsoleValuesGrid(PreviewTools.tools().registers)
        .padding(Metrics.space5)
        .frame(width: Metrics.layout.registersWidth)
        .background(Palette.content)
}

#Preview("Two columns, as the drawer draws them") {
    ConsoleValuesGrid(PreviewTools.tools().special, columns: 2, style: .caption)
        .padding(Metrics.space3)
        .frame(width: Metrics.layout.inspector)
        .background(Palette.raised)
}

#Preview("Two columns at Extra large, the speed under its name") {
    ConsoleValuesGrid(PreviewTools.tools().special, columns: 2, style: .caption)
        .padding(Metrics.space3)
        .frame(width: Metrics.layout.inspector)
        .background(Palette.raised)
        .environment(\.textSize, .extraLarge)
}
#endif
#endif
#endif
