// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// The words the Acknowledgements window says around its notices, as the design's `html/main.html` writes
/// them (board `Mac-Acknowledgements`). The notices themselves come only from the acknowledgements list
/// (ADR 0014).
public enum AcknowledgementsText {
    /// The window's title, the empty state's heading and the iPhone's toolbar button. Welcome's button says
    /// `bios`' own `BIOSText.acknowledgements`.
    public static let title = "Acknowledgements"
    /// The app menu's item that opens the window.
    public static let menuItem = "Acknowledgements…"
    /// Each notice's link to its source.
    public static let viewTheSource = "View the source"
    /// What the link says it does: the source opens outside the app.
    public static let opensInYourBrowser = "(opens in your browser)"
    /// The disclosure under each entry that shows its notice in full, as the list gives it (ADR 0014 §4).
    public static let fullNotice = "Full notice"
    /// The note under the list: which notices iStation's code carries.
    public static let footnote = "iStation’s own code is MIT. Code ported from ProjectPSX keeps its MIT notice; code from Play! keeps its BSD notices."
}
