// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import SwiftUI

/// A short-lived note over the foot of a screen, as the design draws its toast: what just happened, in a
/// raised capsule with an edge and a shadow, and at most one button beside it (Save Screenshot's Show in
/// Finder). VoiceOver announces it as it appears and whenever what it says changes. The screen showing it places it and takes it away.
public struct Toast: View {
    private let text: String
    private let button: (title: String, action: () -> Void)?

    /// A toast saying `text`, with no button.
    public init(_ text: String) {
        self.text = text
        self.button = nil
    }

    /// A toast saying `text`, with a `buttonTitle` button that calls `action`.
    public init(_ text: String, buttonTitle: String, action: @escaping () -> Void) {
        self.text = text
        self.button = (buttonTitle, action)
    }

    public var body: some View {
        HStack(spacing: Metrics.space3) {
            Text(text)
                .textStyle(.body)
                .fixedSize(horizontal: false, vertical: true)
            if let button {
                Button(button.title, action: button.action)
                    .buttonStyle(SheetButtonStyle(.bordered))
            }
        }
        .foregroundStyle(Palette.text)
        .padding(.vertical, Metrics.space2)
        .padding(.leading, Metrics.space4)
        .padding(.trailing, button == nil ? Metrics.space4 : Metrics.space2)
        .background {
            Capsule()
                .fill(Palette.raised)
                .overlay(Capsule().strokeBorder(Palette.separator))
                .shadow(color: Palette.shadow, radius: Metrics.space3, y: Metrics.space1)
        }
        .accessibilityElement(children: .contain)
        // The design's role="status": VoiceOver says what happened without moving there.
        .onAppear { AccessibilityNotification.Announcement(text).post() }
        .onChange(of: text) { _, text in AccessibilityNotification.Announcement(text).post() }
    }
}

#if DEBUG
#Preview("Toast") {
    Toast("Moved to the Trash.")
        .padding(Metrics.space6)
        .background(Palette.screen)
}

#Preview("Toast with a button") {
    Toast("Saved “gpu-test 2026-11-29 at 09.41.12.png” to iStation’s Screenshots folder.", buttonTitle: "Show in Finder") {}
        .padding(Metrics.space6)
        .background(Palette.screen)
}
#endif
