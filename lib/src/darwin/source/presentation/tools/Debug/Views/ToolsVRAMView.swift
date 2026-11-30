// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import PresentationStyles
import SwiftUI

/// The Tools pane's VRAM tab, as the design's `Mac-ToolsVram` draws it: the console's whole VRAM, 1024 ×
/// 512 at 16 bits, at three quarters of its size — narrower when the pane is — each pixel kept sharp, on
/// the picture's ground inside a hairline edge, with the design's placeholder until there is VRAM to show;
/// and the caption. It reads VRAM as it shows and once a second while it does (`VRAMViewModel.watch()`).
struct ToolsVRAMView: View {
    let vram: VRAMViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.space2) {
            ZStack {
                Palette.picture
                if let image = vram.image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.none)
                } else {
                    Text(ToolsText.vramPlaceholder)
                        .textStyle(.caption, monospaced: true)
                        .foregroundStyle(Palette.onScreenSecondary)
                }
            }
            .aspectRatio(VRAMViewModel.shownSize.width / VRAMViewModel.shownSize.height, contentMode: .fit)
            .frame(maxWidth: VRAMViewModel.shownSize.width)
            .overlay(Rectangle().strokeBorder(Palette.separator))
            .accessibilityElement()
            .accessibilityLabel(ToolsText.vramLabel)
            .accessibilityAddTraits(.isImage)
            Text(vram.caption)
                .textStyle(.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await vram.watch() }
    }
}

#if DEBUG
#Preview("VRAM") {
    ToolsVRAMView(vram: PreviewTools.vram())
        .toolsPreview()
}

#Preview("VRAM, held once stopped") {
    ToolsVRAMView(vram: PreviewTools.vram(held: true))
        .toolsPreview()
}

#Preview("VRAM, nothing run yet") {
    ToolsVRAMView(vram: PreviewTools.vram(nothingRun: true))
        .toolsPreview()
}
#endif
#endif
#endif
