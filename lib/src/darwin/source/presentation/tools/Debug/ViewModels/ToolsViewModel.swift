// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessSession
import Foundation
import Observation

/// The personal build's Tools pane, as the design's `Mac-ToolsConsole`, `Mac-ToolsTty`, `Mac-ToolsTrace…`,
/// `Mac-ToolsCompare` and `Mac-ToolsVram` draw it: its tabs — Console, TTY, Trace, Compare and VRAM (5g's,
/// `vram`) — and the Console and TTY tabs' values, read from the player's session between frames: its
/// debug snapshot's registers, PC, HI, LO, SR, CAUSE, EPC and cycles, the instructions it runs a second,
/// and everything the console printed. They are refreshed each frame while the session runs, and hold
/// while it is paused (decided 2026-11-22), and once it has stopped. The Trace and Compare tabs are
/// `recorder` and `compare`.
///
/// It follows the session only while `follow()` runs — the pane's view runs it while it shows, and the
/// player's debug drawer while a run plays — so a pane nobody looks at costs nothing. The pane itself
/// shows only while no run plays, since the player holds the window then, so its Console and TTY tabs
/// show the last run once stopped, and the drawer a running or paused one (5f's ruling, 2026-11-28).
/// Personal builds only (ADR 0026).
@MainActor
@Observable
public final class ToolsViewModel {
    /// The pane's tabs, in the design's order.
    public enum Tab: String, Sendable, CaseIterable {
        /// The CPU's registers and speed.
        case console
        /// What the console printed.
        case tty
        /// Recording a trace.
        case trace
        /// Two traces compared.
        case compare
        /// The console's VRAM, drawn whole.
        case vram

        /// The tab's name in the pane's picker.
        public var name: String {
            switch self {
            case .console: "Console"
            case .tty: "TTY"
            case .trace: "Trace"
            case .compare: "Compare"
            case .vram: "VRAM"
            }
        }
    }

    /// The tab showing.
    public private(set) var tab: Tab = .console
    /// The Trace tab.
    public let recorder: TraceRecorderViewModel
    /// The Compare tab.
    public let compare: TraceCompareViewModel
    /// The VRAM tab, over the same session.
    public let vram: VRAMViewModel
    /// The session's debug values from its latest snapshot; nil before it has powered on.
    public private(set) var debug: PS1DebugSnapshot?
    /// Where the session is in its life, as its latest snapshot says.
    public private(set) var sessionState: ConsoleSessionSnapshot.State = .poweredOff
    /// Instructions the CPU ran a second over the latest frames, at the session's measured frame rate;
    /// nil until the session has measured a whole second since it powered on or reset. Kept while paused
    /// or stopped.
    public private(set) var instructionsPerSecond: Double?

    private let session: any ConsoleSessionControls
    /// The frame and instructions of the snapshot before, to measure from.
    @ObservationIgnored private var lastSample: (frame: Int, instructions: UInt64)?

    /// A pane showing `session`'s values — the player's session — with its Trace and Compare tabs, and its
    /// VRAM tab over the same session.
    public init(session: any ConsoleSessionControls, recorder: TraceRecorderViewModel, compare: TraceCompareViewModel = TraceCompareViewModel()) {
        self.session = session
        self.recorder = recorder
        self.compare = compare
        self.vram = VRAMViewModel(session: session)
    }

    // MARK: - Intents

    /// Shows `tab`.
    public func show(_ tab: Tab) {
        self.tab = tab
    }

    /// Record a Trace… (⇧⌘R): shows the Trace tab and records, if it can.
    public func recordTrace() {
        tab = .trace
        recorder.record()
    }

    /// Follows the session's snapshots until the task running it is cancelled — the pane's view runs it
    /// while it shows — across a stop too: a stop finishes the session's stream after its stopped
    /// snapshot, so the pane then takes the next one and shows whatever powers on after it. A stream that
    /// ends without a stop ends the follow.
    public func follow() async {
        while !Task.isCancelled {
            for await snapshot in await session.snapshots() {
                guard !Task.isCancelled else { return }
                show(snapshot)
            }
            guard sessionState == .stopped else { return }
        }
    }

    /// Shows what `snapshot` says. A snapshot arrives every frame: only what changed is set, so only
    /// what reads it redraws.
    func show(_ snapshot: ConsoleSessionSnapshot) {
        measure(snapshot)
        if sessionState != snapshot.state { sessionState = snapshot.state }
        if debug != snapshot.debugSnapshot { debug = snapshot.debugSnapshot }
    }

    /// Measures the instructions a second from the frames since the snapshot before: what each frame
    /// ran, at the session's frame rate. A run that went back — powered on again, reset — measures afresh.
    private func measure(_ snapshot: ConsoleSessionSnapshot) {
        defer { lastSample = (snapshot.frame, snapshot.instructions) }
        guard let last = lastSample else { return }
        let poweredOnAgain = sessionState == .stopped && snapshot.state == .running
        if poweredOnAgain || snapshot.frame < last.frame || snapshot.instructions < last.instructions {
            if instructionsPerSecond != nil { instructionsPerSecond = nil }
            return
        }
        guard snapshot.state == .running, snapshot.framesPerSecond > 0, snapshot.frame > last.frame else { return }
        let perFrame = Double(snapshot.instructions - last.instructions) / Double(snapshot.frame - last.frame)
        instructionsPerSecond = perFrame * snapshot.framesPerSecond
    }

    // MARK: - What the Console and TTY tabs show

    /// The line over the Console tab's values: where the session stands, at which cycle.
    public var consoleNote: String {
        guard let debug else { return ToolsText.nothingRunYet }
        switch sessionState {
        case .running: return ToolsText.running(atCycle: debug.cycles)
        case .paused: return ToolsText.paused(atCycle: debug.cycles)
        case .stopped: return ToolsText.stopped(atCycle: debug.cycles)
        case .poweredOff: return ToolsText.nothingRunYet
        }
    }

    /// PC, EPC, HI, LO, SR, CAUSE, the cycles and the speed, in the design's order and words, the speed's
    /// unit apart from its figure; none before the session has powered on. The debug drawer shows these too.
    public var special: [ConsoleValue] {
        guard let debug else { return [] }
        let speed = ToolsText.speedParts(instructionsPerSecond)
        return [
            ConsoleValue("pc", Self.hex(debug.pc)), ConsoleValue("epc", Self.hex(debug.epc)),
            ConsoleValue("hi", Self.hex(debug.hi)), ConsoleValue("lo", Self.hex(debug.lo)),
            ConsoleValue("sr", Self.hex(debug.sr)), ConsoleValue("cause", Self.hex(debug.cause)),
            ConsoleValue("cycles", ToolsText.grouped(debug.cycles)), ConsoleValue("speed", speed.figure, unit: speed.unit),
        ]
    }

    /// The 32 general registers, each named by number and by its MIPS name, a zero drawn muted; none
    /// before the session has powered on.
    public var registers: [ConsoleValue] {
        guard let debug else { return [] }
        return debug.registers.prefix(Self.registerNames.count).enumerated().map { index, value in
            ConsoleValue("r\(index) \(Self.registerNames[index])", Self.hex(value), isZero: value == 0)
        }
    }

    /// The instructions a second, as istation-run writes them, or a dash until measured.
    public var speed: String {
        ToolsText.speed(instructionsPerSecond)
    }

    /// Everything the console printed — expansion 2's TTY, and the BIOS's putchar when Settings ›
    /// Personal keeps it — or "Nothing printed yet."
    public var ttyText: String {
        hasPrinted ? debug?.tty ?? "" : ToolsText.nothingPrinted
    }

    /// Whether the console has printed anything.
    public var hasPrinted: Bool {
        !(debug?.tty.isEmpty ?? true)
    }

    /// The R3000A's register names, r0 to r31, as the design's REG_NAMES has them.
    static let registerNames = [
        "zero", "at", "v0", "v1", "a0", "a1", "a2", "a3", "t0", "t1", "t2", "t3", "t4", "t5", "t6", "t7",
        "s0", "s1", "s2", "s3", "s4", "s5", "s6", "s7", "t8", "t9", "k0", "k1", "gp", "sp", "fp", "ra",
    ]

    /// A word as the design's `hex` writes it: "0x" and eight uppercase digits.
    static func hex(_ value: UInt32) -> String {
        let digits = String(value, radix: 16, uppercase: true)
        return "0x" + String(repeating: "0", count: max(0, 8 - digits.count)) + digits
    }
}
#endif
