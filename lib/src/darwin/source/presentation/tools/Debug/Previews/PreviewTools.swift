// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
#if DEBUG
import BusinessPS1
import BusinessSession
import Foundation
import PresentationStyles
import SwiftUI

/// A console session for previews: no console, only a snapshot it holds and gives every stream, so the
/// Tools pane's follow shows it and nothing runs or reads a file.
actor PreviewToolsSession: ConsoleSessionControls {
    private let current: ConsoleSessionSnapshot
    /// The VRAM it gives, built in code; nil, as no console has.
    private var vram: [UInt16]?
    /// Whether it gives its VRAM only once, then none, as a console stopped since.
    private let givesVRAMOnce: Bool

    /// A session doing what `snapshot` says, giving `vram` — once only while `givesVRAMOnce`.
    init(_ snapshot: ConsoleSessionSnapshot, vram: [UInt16]? = nil, givesVRAMOnce: Bool = false) {
        current = snapshot
        self.vram = vram
        self.givesVRAMOnce = givesVRAMOnce
    }

    func pause() {}
    func resume() {}
    func reset() {}
    func stop() {}

    func snapshots() -> AsyncStream<ConsoleSessionSnapshot> {
        let (stream, continuation) = AsyncStream.makeStream(of: ConsoleSessionSnapshot.self)
        continuation.yield(current)
        return stream
    }

    /// The VRAM built in code it was given, if any.
    func vramSnapshot() -> [UInt16]? {
        defer { if givesVRAMOnce { vram = nil } }
        return vram
    }
}

/// The Tools pane's view-models for previews, one per visible state, over the design's own figures
/// (html/main.html's RECORDED: record 1,000 of istation-run's CPU-check trace, and its 60-frame run and
/// divergence), reached through each view-model's initializer and intents (ADR 0021 §3). A recording is
/// scripted and a comparison answered in memory: no preview runs a console, reads or writes a file.
@MainActor
enum PreviewTools {
    /// The design's home folder, made up.
    static let home = URL(fileURLWithPath: "/Users/player", isDirectory: true)
    /// The personal build's own Traces folder under it.
    static let traces = home.appendingPathComponent("Library/Application Support/local.istation.macos.personal/Traces", isDirectory: true)
    /// The design's BIOS, by name only: no preview reads it.
    static let bios = TraceBIOS(url: home.appendingPathComponent("Documents/Console/my-console-bios.bin")) { [] }

    /// The design's recorded CPU state at `cycles`, printing `tty`.
    static func debug(cycles: UInt64 = 19_753, tty: String = "") -> PS1DebugSnapshot {
        PS1DebugSnapshot(
            pc: 3_217_031_752,
            registers: [0, 0, 20235, 8899, 40404, 2_844_222_787, 67, 878_082_202, 0, 1_450_744_508, 3_217_031_772, 86, 0, 0, 0, 0,
                        2_147_549_184, 2_147_483_648, 32, 0, 0, 0, 0, 0, 0, 0, 3_217_031_740, 0, 0, 0, 0, 3_217_031_720],
            hi: 4660, lo: 1_450_744_508, sr: 0, cause: 36, epc: 3_217_031_736,
            cycles: cycles, frame: 1, tty: tty, ttySinceEXE: tty
        )
    }

    // MARK: The pane, the Console and the TTY

    /// The pane once the run has stopped at the design's cycle 19,753, as the pane shows it — the player
    /// holds the window while a run plays — having measured the design's 136 M instructions a second, on
    /// `tab`.
    static func tools(_ tab: ToolsViewModel.Tab = .console, state: ConsoleSessionSnapshot.State = .stopped, tty: String = "") -> ToolsViewModel {
        let tools = pane(state: state, tty: tty)
        tools.show(tab)
        return tools
    }

    /// The pane before anything has run.
    static func nothingRun(_ tab: ToolsViewModel.Tab = .console) -> ToolsViewModel {
        let tools = ToolsViewModel(session: PreviewToolsSession(ConsoleSessionSnapshot()), recorder: recorder())
        tools.show(tab)
        return tools
    }

    /// A pane whose session is in `state`, its values the design's and its speed measured from two frames.
    private static func pane(state: ConsoleSessionSnapshot.State, tty: String) -> ToolsViewModel {
        let last = ConsoleSessionSnapshot(state: state, frame: 61, framesPerSecond: state == .running ? 60 : 0,
                                          instructions: 1_698_623 + 2_266_667, debugSnapshot: debug(tty: tty))
        let tools = ToolsViewModel(session: PreviewToolsSession(last), recorder: recorder())
        tools.show(ConsoleSessionSnapshot(state: .running, frame: 60, framesPerSecond: 60, instructions: 1_698_623, debugSnapshot: debug(tty: tty)))
        tools.show(ConsoleSessionSnapshot(state: .running, frame: 61, framesPerSecond: 60, instructions: 1_698_623 + 2_266_667, debugSnapshot: debug(tty: tty)))
        tools.show(last)
        return tools
    }

    // MARK: VRAM

    /// A VRAM built in code, 1024 × 512 15-bit halfwords: red rising across, green down, blue in diagonal
    /// bands, and a white frame at the 320 × 240 display area's edge, so each pixel and the three-quarter
    /// scale show. Never a game's.
    nonisolated static let vramPattern: [UInt16] = (0..<VRAMViewModel.height).flatMap { y in
        (0..<VRAMViewModel.width).map { x -> UInt16 in
            if (x == 0 || x == 319) && y < 240 || (y == 0 || y == 239) && x < 320 { return 0x7FFF }
            let red = UInt16((x >> 5) & 31), green = UInt16((y >> 4) & 31), blue = UInt16(((x + y) >> 6) & 31)
            return red | green << 5 | blue << 10
        }
    }

    /// The VRAM tab showing `vramPattern`; held from before the console stopped while `held`, and before
    /// anything has run while `nothingRun`. It reads what it shows as the tab does, from a preview session.
    static func vram(held: Bool = false, nothingRun: Bool = false) -> VRAMViewModel {
        let session = PreviewToolsSession(ConsoleSessionSnapshot(), vram: nothingRun ? nil : vramPattern, givesVRAMOnce: held)
        let vram = VRAMViewModel(session: session)
        Task { @MainActor in
            await vram.refresh()
            if held { await vram.refresh() }
        }
        return vram
    }

    /// The pane on its VRAM tab, showing `vramPattern`.
    static func vramPane() -> ToolsViewModel {
        let tools = ToolsViewModel(session: PreviewToolsSession(ConsoleSessionSnapshot(), vram: vramPattern), recorder: recorder())
        tools.show(.vram)
        return tools
    }

    // MARK: Trace

    /// The design's 60-frame run, as istation-run reported it, its time chosen to give its 136 M a second.
    nonisolated static let report = TraceReport(frames: 60, instructions: 1_698_623, cpuCycles: 33_972_213, seconds: 0.01249)

    /// A recorder over the design's BIOS and the personal build's Traces folder, whose recordings
    /// `script` plays; by default one that never ends until stopped.
    static func recorder(bios: TraceBIOS? = bios, script: @escaping TraceRecordingRun = { _, _ in await waitUntilStopped() }) -> TraceRecorderViewModel {
        TraceRecorderViewModel(folder: traces, home: home, bios: bios, options: TraceOptions(), run: script)
    }

    /// The recorder recording, at the design's frame 23 of 60.
    static func recording() -> TraceRecorderViewModel {
        let recorder = recorder { _, progress in
            await progress(23)
            return await waitUntilStopped()
        }
        recorder.record()
        return recorder
    }

    /// The recorder powering on, before its first frame.
    static func poweringOn() -> TraceRecorderViewModel {
        let recorder = recorder()
        recorder.record()
        return recorder
    }

    /// The recorder's done sheet over the design's run.
    static func done() -> TraceRecorderViewModel {
        let recorder = recorder { _, progress in
            await progress(60)
            return .finished(report)
        }
        recorder.record()
        return recorder
    }

    /// The Trace tab once the done sheet has closed: the design's run as the last recording.
    static func lastRecording() -> TraceRecorderViewModel {
        let recorder = done()
        Task { @MainActor in
            await recorder.settled()
            recorder.finish()
        }
        return recorder
    }

    /// The recorder stopped at the design's frame 23.
    static func stopped() -> TraceRecorderViewModel {
        let recorder = recording()
        Task { @MainActor in
            while recorder.frame < 23 { try? await Task.sleep(for: .milliseconds(1)) }
            recorder.stop()
        }
        return recorder
    }

    /// The recorder failed at power-on: a BIOS of the wrong size.
    static func failed() -> TraceRecorderViewModel {
        let recorder = recorder { _, _ in .failed(.powerOn, "PS1TracingConsole.powerOn(bios:tracer:) threw PS1Error.biosSize(271384)") }
        recorder.record()
        return recorder
    }

    /// Waits until the recording's task is cancelled — Stop — then says it stopped.
    private static func waitUntilStopped() async -> TraceRecordingOutcome {
        while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)) }
        return .stopped
    }

    // MARK: Compare

    /// The design's two traces, by name only.
    static let left = traces.appendingPathComponent("cpu-check.trace")
    static let right = traces.appendingPathComponent("zero-image.trace")

    /// The design's divergence: the CPU-check image against an image of zeros, as istation-run printed it.
    nonisolated static let divergence = TraceComparison(verdict: .diverged(atRecord: 0), text: """
        first divergence at record 0 of 56689 and 56625: word
          left:  instruction(DataTracing.InstructionRecord(pc: 3217031168, word: 1082155008, cycles: 20, registerChecksum: 7196740607524074293))
          right: instruction(DataTracing.InstructionRecord(pc: 3217031168, word: 0, cycles: 20, registerChecksum: 7196740607524074293))
        """)

    /// A trace against itself, as istation-run printed it.
    nonisolated static let identical = TraceComparison(verdict: .identical, text: "identical: 60 records")

    /// A comparison of the design's two traces that finds `finding`, compared already when `compared`.
    static func compare(_ finding: TraceComparison = divergence, chosen: Bool = true, compared: Bool = true) -> TraceCompareViewModel {
        let compare = TraceCompareViewModel(left: chosen ? left : nil, right: chosen ? right : nil) { _, _ in finding }
        if compared { compare.compare() }
        return compare
    }
}

extension View {
    /// A tab drawn as the pane draws it: inset as the pane insets it, across the library's content area at
    /// the design's window size (the window less the sidebar), on its background.
    func toolsPreview() -> some View {
        padding(.vertical, Metrics.space4)
            .padding(.horizontal, Metrics.space5)
            .frame(width: Metrics.layout.windowWidth - Metrics.layout.sidebar, alignment: .topLeading)
            .textStyle(.body)
            .foregroundStyle(Palette.text)
            .background(Palette.content)
    }
}
#endif
#endif
