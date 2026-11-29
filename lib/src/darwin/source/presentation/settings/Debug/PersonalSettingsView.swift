// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if os(macOS)
import AppKit
#endif
import PresentationStyles
import SwiftUI
import UniformTypeIdentifiers

/// Settings' Personal tab, personal builds only (ADR 0026), as the design's `Mac-SettingsPersonal` draws
/// it: where the Tools pane's recordings write their traces — the app's own Traces folder until another is
/// chosen through the file picker, with Show in Finder and Choose… — whether the player shows the debug
/// drawer while a run plays, whether a run keeps what the BIOS prints through its putchar, and a caption
/// saying the tab is the personal build's. The app hands each on: the folder to the recorder, the drawer's
/// option to the player, the putchar's to the session's next power-on.
struct PersonalSettingsView: View {
    @Bindable var viewModel: SettingsViewModel
    /// Shows the trace folder in the Finder: the system's way in the app, nothing in the previews.
    var reveal: @MainActor (URL) -> Void = PersonalSettingsView.openInFinder

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: Metrics.space4, verticalSpacing: Metrics.space4) {
            if viewModel.traceFolder != nil {
                traceFolder
            }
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
        .fileImporter(isPresented: $viewModel.isChoosingTraceFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let folder) = result { viewModel.useTraceFolder(folder) }
        }
    }

    /// The trace folder's row: the folder, written from "~", over Show in Finder and Choose….
    private var traceFolder: some View {
        GridRow {
            SettingsRowName(SettingsText.traceFolder, width: Metrics.layout.personalLabelWidth)
            VStack(alignment: .leading, spacing: Metrics.space2) {
                Text(viewModel.traceFolderShown)
                    .textStyle(.caption, monospaced: true)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Metrics.space2) {
                    Button(SettingsText.showInFinder) {
                        if let folder = viewModel.traceFolderToShow() { reveal(folder) }
                    }
                    Button(SettingsText.choose) { viewModel.chooseTraceFolder() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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

    /// Opens `folder` in a Finder window, on the Mac; the iPhone has no Finder.
    @MainActor static func openInFinder(_ folder: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(folder)
        #endif
    }
}

#if DEBUG
#Preview("Personal") {
    let settings = PreviewSettings.settings(tab: .personal)
    PersonalSettingsView(viewModel: settings, reveal: { _ in })
        .previewed(with: settings)
}

#Preview("Personal, both options off") {
    let settings = PreviewSettings.settings(tab: .personal, showsDebugDrawer: false, keepsBIOSPutchar: false)
    PersonalSettingsView(viewModel: settings, reveal: { _ in })
        .previewed(with: settings)
}

#Preview("Personal, another trace folder") {
    let settings = PreviewSettings.settings(tab: .personal, traceFolder: PreviewSettings.chosenTraceFolder)
    PersonalSettingsView(viewModel: settings, reveal: { _ in })
        .previewed(with: settings)
}
#endif
#endif
