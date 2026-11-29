// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import SwiftUI

/// The design's alert with a Details disclosure: a symbol in its tone, the question or what happened,
/// an explanation in plain words, the exact call behind it under Details (closed until the person
/// opens it), and its buttons. SwiftUI's `.alert` can't hold a disclosure, so present it with
/// `.sheet`; each button's action decides what happens next. Cancel is bound to Escape and the
/// primary button to Return; a destructive button is never the default.
public struct DetailsAlert: View {
    /// One of the alert's buttons.
    public struct Action: Sendable {
        /// How a button is drawn and which key presses it.
        public enum Role: Sendable {
            /// Leaves things as they were — "Cancel": bordered, bound to Escape.
            case cancel
            /// Goes ahead, safely — "Remove", "Load", "Locate…", "OK": the accent's default button.
            case primary
            /// Goes ahead and can't be undone — "Reset", "Replace", "Move to Trash": the danger fill.
            case destructive
            /// Another way out — "Save First…", "Remove from Library": bordered.
            case secondary
        }

        /// The button's title, in title case.
        public let title: String
        /// How it's drawn and which key presses it.
        public let role: Role
        let perform: @MainActor () -> Void

        /// A button that runs `perform` when pressed.
        public init(_ title: String, role: Role = .secondary, perform: @escaping @MainActor () -> Void) {
            self.title = title
            self.role = role
            self.perform = perform
        }
    }

    private let title: String
    private let message: String
    private let details: String?
    private let tone: Tone
    private let actions: [Action]
    @State private var showsDetails: Bool

    /// An alert asking or telling `title`, explained by `message`, with the exact call in `details`
    /// (nil for no disclosure), led by `tone`'s symbol. Details start closed unless `showsDetails`.
    public init(_ title: String, message: String, details: String? = nil, tone: Tone = .warning, showsDetails: Bool = false, actions: [Action]) {
        self.title = title
        self.message = message
        self.details = details
        self.tone = tone
        self.actions = actions
        _showsDetails = State(initialValue: showsDetails)
    }

    public var body: some View {
        VStack(spacing: Metrics.space3) {
            Image(systemName: tone.symbol)
                .textStyle(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(tone.foreground)
                .accessibilityHidden(true)
            Text(title)
                .textStyle(.headline, weight: .bold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .textStyle(.callout)
                .fixedSize(horizontal: false, vertical: true)
            if let details {
                DisclosureGroup(isExpanded: $showsDetails) {
                    CodeBlock(details)
                } label: {
                    Text("Details")
                }
                .disclosureGroupStyle(DetailsDisclosureStyle())
            }
            buttonRow
                .padding(.top, Metrics.space1)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.text)
        .padding(Metrics.space5)
        .frame(width: Metrics.layout.alertWidth)
        .background(Palette.raised)
        .presentationBackground(Palette.raised)
    }

    @ViewBuilder private var buttonRow: some View {
        #if os(macOS)
        // Side by side, as macOS lays an alert's buttons out, while every title fits its half; else
        // stacked, the default button on top, as macOS stacks an alert's long titles, so none is cut short.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Metrics.space2) {
                ForEach(actions.indices, id: \.self) { button(actions[$0]) }
            }
            VStack(spacing: Metrics.space2) {
                ForEach(actions.indices.reversed(), id: \.self) { button(actions[$0]) }
            }
        }
        #else
        VStack(spacing: Metrics.space2) {
            ForEach(actions.indices, id: \.self) { button(actions[$0]) }
        }
        #endif
    }

    private func button(_ action: Action) -> some View {
        // A title is never cut short: a longer one takes more of the row, as the design's flexed buttons do.
        Button(action: action.perform) {
            Text(action.title)
                .fixedSize()
        }
        .buttonStyle(SheetButtonStyle(kind(of: action.role), fillsWidth: true))
        .keyboardShortcut(shortcut(of: action.role))
    }

    private func kind(of role: Action.Role) -> SheetButtonStyle.Kind {
        switch role {
        case .cancel, .secondary: .bordered
        case .primary: .primary
        case .destructive: .destructive
        }
    }

    private func shortcut(of role: Action.Role) -> KeyboardShortcut? {
        switch role {
        case .cancel: Shortcut.closeWindow.keyboardShortcut
        case .primary: .defaultAction
        case .destructive, .secondary: nil
        }
    }
}

#if DEBUG
#Preview("Details closed") {
    DetailsAlert(
        "Reset the console?", message: "The game starts again from the beginning. Anything you haven’t saved is lost.",
        details: "PS1Console.powerOn(bios:) with my-console-bios.bin (524,288 bytes)",
        actions: [DetailsAlert.Action("Cancel", role: .cancel) {}, DetailsAlert.Action("Reset", role: .destructive) {}]
    )
}

#Preview("Details open") {
    DetailsAlert(
        "Reset the console?", message: "The game starts again from the beginning. Anything you haven’t saved is lost.",
        details: "PS1Console.powerOn(bios:) with my-console-bios.bin (524,288 bytes)", showsDetails: true,
        actions: [DetailsAlert.Action("Cancel", role: .cancel) {}, DetailsAlert.Action("Reset", role: .destructive) {}]
    )
}

#Preview("Information") {
    DetailsAlert(
        "Remove “Harbor Lights (USA)” from your library?",
        message: "The disc image stays on your Mac, and so do its save states and memory card. You can add it again any time.",
        details: "Deletes its entry and bookmark from library.json in iStation’s container.\nLeaves ~/Games/PS1/Harbor Lights (USA).cue untouched.",
        tone: .info,
        actions: [DetailsAlert.Action("Cancel", role: .cancel) {}, DetailsAlert.Action("Remove", role: .primary) {}]
    )
}

#Preview("Long titles") {
    // Titles that can't sit side by side in the alert's width stack, the default button on top.
    DetailsAlert(
        "Reset the console?", message: "The game starts again from the beginning. Anything you haven’t saved is lost.",
        details: "PS1Console.powerOn(bios:) with my-console-bios.bin (524,288 bytes)",
        actions: [
            DetailsAlert.Action("Cancel", role: .cancel) {}, DetailsAlert.Action("Save a State First…", role: .secondary) {},
            DetailsAlert.Action("Reset Without Saving", role: .destructive) {},
        ]
    )
}

#Preview("Error") {
    DetailsAlert(
        "This save can’t be loaded", message: "Slot 2 was saved by an earlier iStation in format 1. This version reads format 2.",
        details: "loadState(_:) threw SaveStateError.unsupportedVersion(found: 1, supported: 2...2)", tone: .danger,
        actions: [DetailsAlert.Action("OK", role: .primary) {}]
    )
}
#endif
