// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import PresentationStyles
import SwiftUI

/// Settings' Personal tab, personal builds only (ADR 0016), as the design's `Mac-SettingsPersonal` draws
/// it: whether the player shows the debug drawer while a run plays, whether a run keeps what the BIOS
/// prints through its putchar, and a caption saying the tab is the personal build's. Both options are
/// kept now; what they do is 5f's, with the drawer and the Tools pane, as is the tab's trace-folder row.
struct PersonalSettingsView: View {
    let viewModel: SettingsViewModel

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: Metrics.space4, verticalSpacing: Metrics.space4) {
            option(SettingsText.showDebugDrawer, isOn: Binding(
                get: { viewModel.showsDebugDrawer },
                set: { viewModel.showDebugDrawer($0) }
            ))
            option(SettingsText.keepBIOSPutchar, isOn: Binding(
                get: { viewModel.keepsBIOSPutchar },
                set: { viewModel.keepBIOSPutchar($0) }
            ))
            GridRow {
                // An empty cell as wide as the column of names, and no taller than nothing. Left unsized,
                // it made the Grid measure the caption's column narrower than the window (measured).
                Color.clear
                    .frame(width: Metrics.layout.personalLabelWidth, height: 0)
                Text(SettingsText.personalOnly)
                    .textStyle(.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    // The column's whole width, so the caption wraps where the design's does.
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .settingsTab()
    }

    /// A row: the option's name in the tab's column of names, which turns it on and off as the design's
    /// label does, then its checkbox in the accent, which carries the same name for VoiceOver.
    private func option(_ name: String, isOn: Binding<Bool>) -> some View {
        GridRow {
            SettingsRowName(name, width: Metrics.layout.personalLabelWidth)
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
#Preview("Personal") {
    let settings = PreviewSettings.settings(tab: .personal)
    PersonalSettingsView(viewModel: settings)
        .previewed(with: settings)
}

#Preview("Personal, both options off") {
    let settings = PreviewSettings.settings(tab: .personal, showsDebugDrawer: false, keepsBIOSPutchar: false)
    PersonalSettingsView(viewModel: settings)
        .previewed(with: settings)
}
#endif
#endif
