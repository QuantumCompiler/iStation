// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// The words the Settings window says, as the design's `html/main.html` has them (boards
/// `Mac-SettingsVideo`, `Mac-SettingsAppearance` and `Mac-SettingsPersonal`). The theme's and the text
/// size's choices, and Video's scale and shape, are named by `styles`' `Theme.name`, `TextSize.name`,
/// `PictureScale.name` and `PictureShape.name`.
enum SettingsText {
    // MARK: The tabs

    /// The Video tab's name.
    static let video = "Video"
    /// The Appearance tab's name.
    static let appearance = "Appearance"

    // MARK: Video

    /// The scale row's name.
    static let scale = "Scale"
    /// The shape row's name.
    static let shape = "Shape"
    /// The smoothing option.
    static let smoothPicture = "Smooth the picture"
    /// The HUD's frame counter's option.
    static let showFrameCounter = "Show the frame counter while playing"
    /// The renderer row's name.
    static let renderer = "Renderer"
    /// The one renderer there is until 6j gives a choice, written as plain text.
    static let software = "Software"

    // MARK: Appearance

    /// The theme row's name.
    static let theme = "Theme"
    /// The text-size row's name.
    static let textSize = "Text size"
    /// The motion row's name.
    static let motion = "Motion"
    /// What the motion row says: motion is the system's to set.
    static let motionFollowsTheSystem = "Follows Reduce Motion in System Settings › Accessibility."
    /// The preview row's name.
    static let preview = "Preview"
    /// The sample game's state in the preview row.
    static let previewState = "Running"
    /// The sample game's name in the preview row: the design's own made-up game.
    static let previewName = "Harbor Lights (USA)"
    /// The sample game's serial in the preview row, as the design writes it.
    static let previewSerial = "SLUS-01042"
    /// The preview row's button.
    static let play = "Play"

    #if PERSONAL_BUILD
    // MARK: Personal (personal builds only)

    /// The Personal tab's name.
    static let personal = "Personal"
    /// The trace folder's row.
    static let traceFolder = "Trace folder"
    /// Opens the trace folder in the Finder.
    static let showInFinder = "Show in Finder"
    /// Chooses another trace folder through the file picker.
    static let choose = "Choose…"
    /// The debug drawer's option.
    static let showDebugDrawer = "Show the debug drawer while playing"
    /// The BIOS output's option.
    static let keepBIOSPutchar = "Keep the BIOS’s putchar output"
    /// The tab's closing caption.
    static let personalOnly = "This tab, the Tools pane and the debug drawer exist only in personal builds."
    #endif
}
