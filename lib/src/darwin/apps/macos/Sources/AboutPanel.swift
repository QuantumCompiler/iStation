// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import AppKit
import PresentationAcknowledgements
import PresentationStyles

/// The standard About panel, with what the design's `Mac-About` board says (`About`): the design's disc
/// in the accent while the app has no icon of its own, the app's name, the version and build from the
/// bundle — "Version 0.1.0 (2)" — and in its credits the build routine that made the app and what it
/// plays, centred in the caption style's muted color at the text size Settings holds. The panel is
/// AppKit's, drawn in the app's appearance; the board's Acknowledgements… button is the menu item after
/// About, since the standard panel holds no button.
@MainActor
enum AboutPanel {
    /// Shows the panel, its credits at `textSize`.
    static func show(textSize: TextSize) {
        let about = About(info: Bundle.main.infoDictionary ?? [:], isPersonalBuild: isPersonalBuild)
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        let credits = NSAttributedString(string: about.credits, attributes: [
            .font: NSFont.systemFont(ofSize: Typography.pointSize(.caption, textSize: textSize)),
            .foregroundColor: NSColor(Palette.secondaryText),
            .paragraphStyle: centred,
        ])
        var options: [NSApplication.AboutPanelOptionKey: Any] = [
            .applicationName: About.name,
            .applicationVersion: about.version,
            .version: about.build,
            .credits: credits,
        ]
        if let icon = designIcon {
            options[.applicationIcon] = icon
        }
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    /// The design's disc in the accent's text color, while the bundle names no icon of its own; nil once
    /// it does, so the panel shows the app's icon.
    private static var designIcon: NSImage? {
        let info = Bundle.main.infoDictionary ?? [:]
        guard info["CFBundleIconName"] == nil, info["CFBundleIconFile"] == nil else { return nil }
        let configuration = NSImage.SymbolConfiguration(pointSize: Metrics.mac.aboutIcon, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(Palette.accentText)]))
        return NSImage(systemSymbolName: Symbols.disc, accessibilityDescription: About.name)?.withSymbolConfiguration(configuration)
    }

    /// Whether the personal routine built the app.
    private static var isPersonalBuild: Bool {
        #if PERSONAL_BUILD
        true
        #else
        false
        #endif
    }
}
