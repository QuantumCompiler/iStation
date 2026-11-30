// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import Foundation
import PresentationStyles

/// Every word the Tools pane shows, as the design's `html/main.html` writes it (the `Mac-Tools…` boards),
/// and the few the design has no state for — a console that hasn't run, a recording or a comparison that
/// failed — in the same voice. Personal builds only (ADR 0026).
enum ToolsText {
    // MARK: The pane

    /// The pane's title, the sidebar's place.
    static let title = "Tools"
    /// What VoiceOver calls the tabs' picker: the design's `aria-label`.
    static let tool = "Tool"

    // MARK: Console

    /// The Console tab's line while the console is paused, as the design writes it.
    static func paused(atCycle cycles: UInt64) -> String { "Paused at cycle \(grouped(cycles))." }
    /// The Console tab's line while it runs.
    static func running(atCycle cycles: UInt64) -> String { "Running at cycle \(grouped(cycles))." }
    /// The Console tab's line once it has stopped: the last values the session kept.
    static func stopped(atCycle cycles: UInt64) -> String { "Stopped at cycle \(grouped(cycles))." }
    /// The Console tab's line before anything has run.
    static let nothingRunYet = "Nothing has run yet."
    /// The speed's value before a whole second has been measured.
    static let unmeasured = "—"

    /// Instructions a second as `istation-run` writes them, in millions ("136 M instructions/s"), with a
    /// tenth below ten million, since the paced console runs a few; under a million, in full; a dash
    /// until measured.
    static func speed(_ instructionsPerSecond: Double?) -> String {
        let parts = speedParts(instructionsPerSecond)
        return parts.unit.map { "\(parts.figure) \($0)" } ?? parts.figure
    }

    /// The speed's figure and its unit apart — "136 M" and "instructions/s" — so the Console's grid can
    /// set the unit under its figure where a cell is too narrow for both, never breaking either; a dash,
    /// with no unit, until measured.
    static func speedParts(_ instructionsPerSecond: Double?) -> (figure: String, unit: String?) {
        guard let rate = instructionsPerSecond else { return (unmeasured, nil) }
        if rate >= 9_950_000 { return ("\(Int((rate / 1e6).rounded())) M", perSecond) }
        if rate >= 1_000_000 { return (String(format: "%.1f M", rate / 1e6), perSecond) }
        return (Figures.grouped(Int(rate.rounded())), perSecond)
    }

    /// The speed's unit, as `istation-run` writes it.
    static let perSecond = "instructions/s"

    // MARK: TTY

    /// The TTY while the console has printed nothing, as the design writes it.
    static let nothingPrinted = "Nothing printed yet."
    /// The TTY's caption.
    static let ttyNote = "What the console prints through expansion 2, and through the BIOS’s putchar when Settings › Personal keeps it."

    // MARK: VRAM

    /// What VoiceOver calls VRAM's picture: the design's `aria-label`.
    static let vramLabel = "VRAM, 1024 by 512 pixels, 16-bit"
    /// What VRAM's box says before the session has had a console to read, as the design writes it.
    static let vramPlaceholder = "VRAM · 1024 × 512 · 16-bit"
    /// VRAM's caption: the design's first sentence, then what it is. The design's second, “Drawn from the
    /// console’s VRAM after each frame.”, isn't so: the pane shows only while no run plays.
    static let vramCaption = "Shown at three quarters size. The console’s VRAM as it last held it, read whenever a run pauses."
    /// What the caption adds while VRAM shows as it was before the console stopped.
    static let vramHeld = "The console has stopped since: this is its VRAM as it last read."

    // MARK: Trace's form

    /// What VoiceOver calls the form: the design's `aria-label`.
    static let recordATrace = "Record a trace"
    /// The Tools menu's item, as the Layout board's MENUS writes it.
    static let recordATraceItem = "Record a Trace…"
    static let frames = "Frames"
    static let instructionTrace = "Instruction trace"
    static let fullStateEvery = "Full state every"
    static let instructions = "instructions"
    static let frameTrace = "Frame trace"
    static let startAtFrame = "Start at frame"
    static let savesTo = "Saves to"
    static let record = "Record"
    /// Record's tooltip, naming the design's ⇧⌘R from the shortcut list.
    static let recordHelp = Shortcut.recordTrace.help(record)
    static let theSameRun = "The same run from Terminal"
    /// The heading over the frame trace's own command.
    static let framesSideBySide = "Frame traces side by side"
    static let lastRecording = "Last recording"

    // MARK: Trace's job

    static let recordingATrace = "Recording a trace"
    /// The job's subtitle: where the traces go.
    static func to(_ folder: String) -> String { "To \(folder) · personal build" }
    static let powerOn = "Power on with your BIOS"
    static func run(_ frames: Int) -> String { "Run \(Figures.grouped(frames)) frames" }
    static let finish = "Finish the trace files"
    /// The frames step's detail.
    static func frames(_ frame: Int, of total: Int) -> String { "\(Figures.grouped(frame)) of \(Figures.grouped(total))" }
    static let framesRecorded = "Frames recorded"
    /// The progress bar's line.
    static func frame(_ frame: Int, of total: Int) -> String { "Frame \(Figures.grouped(frame)) of \(Figures.grouped(total))" }
    /// A stopped recording's summary, as the design writes it (decided 2026-11-22).
    static func stopped(atFrame frame: Int) -> String {
        "Stopped at frame \(Figures.grouped(frame)). A trace can’t be resumed, so iStation deleted the unfinished files."
    }
    /// A failed recording's summary, above the call that threw.
    static let couldntRecord = "The trace couldn’t be recorded."
    static let stop = "Stop"
    static let done = "Done"
    static let close = "Close"
    static let recordAgain = "Record Again"

    // MARK: Compare

    static let left = "Left"
    static let right = "Right"
    static let compare = "Compare"
    /// A trace button's title before a trace is chosen.
    static let choose = "Choose…"
    /// The chooser's titles and note, as the design's pickers write them.
    static let chooseLeft = "Choose the left trace"
    static let chooseRight = "Choose the right trace"
    static let traceFiles = "TraceKit trace files."
    static let chooseConfirmation = "Choose"
    /// The result's headline when the first record differs, as the design writes it.
    static let differAtFirst = "They differ at the first record"
    /// The result's headline when a later record differs.
    static func differ(atRecord record: Int) -> String { "They differ at record \(Figures.grouped(record))" }
    static let identical = "They’re identical"
    static let agreeToTheShortersEnd = "They agree until the shorter one ends"
    static let couldntCompare = "They couldn’t be compared"

    /// `value` grouped by thousands, as the design's `fmtInt` writes it.
    static func grouped(_ value: UInt64) -> String {
        Figures.grouped(Int(clamping: value))
    }
}
#endif
