// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import Foundation
@testable import PresentationTools
import Testing

/// The Tools pane's words are the design's own: every one it shows that the prototype (`html/main.html`)
/// draws is there as it is written, read by its repository path, read-only. The few the design has no
/// state for — a console not run yet, a recording or a comparison that failed — are pinned here instead.
@Suite("Tools text") struct ToolsTextTests {
    /// html/main.html, located from this file (lib/src/darwin/tests/presentation/tools/ToolsTextTests.swift).
    static let prototype = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("documentation/design/darwin/html/main.html")

    @Test("Every word the design draws is in html/main.html as the pane writes it")
    func everyWordIsTheDesigns() throws {
        let design = try String(contentsOf: Self.prototype, encoding: .utf8)
        let words = [
            "['console', 'Console'], ['tty', 'TTY'], ['trace', 'Trace'], ['compare', 'Compare']", #"aria-label="\#(ToolsText.tool)""#,
            // The pane shows the last run once it has stopped; the drawer, which writes no line, a playing one.
            "'Stopped at cycle ' + fmtInt(RECORDED.cycles) + '.",
            "['pc', hex(RECORDED.pc)], ['epc', hex(RECORDED.epc)], ['hi', hex(RECORDED.hi)], ['lo', hex(RECORDED.lo)], ['sr', hex(RECORDED.sr)], ['cause', hex(RECORDED.cause)], ['cycles', fmtInt(RECORDED.cycles)], ['speed', RECORDED.rate]",
            "name: 'r' + i + ' ' + REG_NAMES[i]", "rate: '136 M instructions/s'",
            ">\(ToolsText.nothingPrinted)<", ">\(ToolsText.ttyNote)<",
            #"aria-label="\#(ToolsText.recordATrace)""#,
            ">\(ToolsText.frames)</label>", ">\(ToolsText.instructionTrace)</label>", ">\(ToolsText.fullStateEvery)</label>",
            ">\(ToolsText.instructions)</span>", ">\(ToolsText.frameTrace)</label>", ">\(ToolsText.startAtFrame)</label>",
            ">\(ToolsText.savesTo)</span>", #"title="\#(ToolsText.recordHelp)">\#(ToolsText.record)</button>"#,
            ">\(ToolsText.theSameRun)</div>", ">\(ToolsText.lastRecording)</div>", ">\(ToolsText.framesSideBySide)</div>",
            #"T.framesCommand = '.build/release/istation-run frames "$HOME/Library/Application Support/local.istation.macos.personal/Traces/frames.trace"'"#,
            "muted\">cpu.trace</span>", "muted\">frames.trace</span>",
            "SH.title = '\(ToolsText.recordingATrace)'", "SH.subtitle = 'To ", " · personal build'",
            "['\(ToolsText.powerOn)', BIOS_OK.file], ['Run ' + j.total + ' frames', j.step >= 1 ? fmtInt(Math.min(j.n, j.total)) + ' of ' + j.total : ''], ['\(ToolsText.finish)', 'cpu.trace, frames.trace']",
            "label: '\(ToolsText.framesRecorded)', text: 'Frame ' + j.n + ' of ' + j.total",
            "J.summary = 'Stopped at frame ' + j.n + '. A trace can’t be resumed, so iStation deleted the unfinished files.'",
            "sbtn('\(ToolsText.stop)', ''", "sbtn('\(ToolsText.done)', 'btn-primary'", "sbtn('\(ToolsText.close)', ''", "sbtn('\(ToolsText.recordAgain)', 'btn-primary', { type: 'traceStart' })",
            ">\(ToolsText.left)</span>", ">\(ToolsText.right)</span>", ">\(ToolsText.compare)</button>",
            "title: '\(ToolsText.chooseLeft)'", "title: '\(ToolsText.chooseRight)'", "note: '\(ToolsText.traceFiles)', ok: '\(ToolsText.chooseConfirmation)'",
            "headline: '\(ToolsText.differAtFirst)'",
            // The VRAM tab (5g), after the four.
            "tabs.push(['vram', 'VRAM'])", #"aria-label="\#(ToolsText.vramLabel)""#,
            ">\(ToolsText.vramPlaceholder)<", ">Shown at three quarters size. ",
        ]
        for word in words {
            #expect(design.contains(word), "html/main.html doesn't say \(word)")
        }
        #expect(ToolsText.stopped(atCycle: 19_753) == "Stopped at cycle 19,753.")
        #expect(ToolsText.stopped(atFrame: 23) == "Stopped at frame 23. A trace can’t be resumed, so iStation deleted the unfinished files.")
        // The recording's subtitle names the app's own Traces folder, as the design writes it (5f).
        let traces = "~/Library/Application Support/local.istation.macos.personal/Traces"
        #expect(design.contains("SH.subtitle = '\(ToolsText.to(traces))'"))
        #expect(design.contains("T.folder = '\(traces)'") && design.contains("where: '\(traces)', note: '\(ToolsText.traceFiles)'"))
        #expect(!design.contains("~/Traces"), "the design names no ~/Traces: traces go to the app's own folder")
        #expect(ToolsText.run(60) == "Run 60 frames" && ToolsText.frames(23, of: 60) == "23 of 60" && ToolsText.frame(23, of: 60) == "Frame 23 of 60")
    }

    @Test("The words the design has no state for")
    func theWordsOfStatesTheDesignDoesntDraw() {
        #expect(ToolsText.nothingRunYet == "Nothing has run yet.")
        // A session running or paused under the pane, which the app's window model doesn't show: the
        // player holds the window while a run plays (5f's ruling, 2026-11-28).
        #expect(ToolsText.running(atCycle: 33_972_213) == "Running at cycle 33,972,213.")
        #expect(ToolsText.paused(atCycle: 19_753) == "Paused at cycle 19,753.")
        #expect(ToolsText.couldntRecord == "The trace couldn’t be recorded.")
        #expect(ToolsText.choose == "Choose…")
        #expect(ToolsText.differ(atRecord: 1_234) == "They differ at record 1,234")
        #expect(ToolsText.identical == "They’re identical")
        #expect(ToolsText.agreeToTheShortersEnd == "They agree until the shorter one ends")
        #expect(ToolsText.couldntCompare == "They couldn’t be compared")
        // VRAM's caption says what it is, as the design's now does: the pane shows only while no run
        // plays, so VRAM is read when a run pauses, never after each frame.
        #expect(ToolsText.vramCaption == "Shown at three quarters size. The console’s VRAM as it last held it, read whenever a run pauses.")
        // VRAM held from before the console stopped, which the design's still board doesn't draw.
        #expect(ToolsText.vramHeld == "The console has stopped since: this is its VRAM as it last read.")
    }
}
#endif
