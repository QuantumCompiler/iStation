// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessSession
import DataTracing
import Foundation
@testable import PresentationTools
import SupportMIPS
import SupportSandbox

// MARK: - Images built in code: never Sony's BIOS, never a game

/// A 512 KB BIOS image that counts in t1 forever and stores each count at the start of RAM, so every
/// frame's RAM differs from the last: SR written first, as a BIOS's first instruction writes it.
func countingBIOS() -> [UInt8] {
    image(of: [
        MIPS.mtc0(zero, 12), MIPS.lui(s0, 0x8000),
        MIPS.addiu(t1, t1, 1), MIPS.sw(t1, 0, s0), MIPS.beq(zero, zero, -3), MIPS.nop,
    ], size: PS1Bus.biosSize)
}

/// A 512 KB BIOS image that counts as `countingBIOS()` does and, each count, fills VRAM's first 16 pixels
/// with its low 24 bits as the colour (GP0(02h), written to GP0's port), so every frame's VRAM differs
/// from the last too.
func drawingBIOS() -> [UInt8] {
    image(of: [
        MIPS.mtc0(zero, 12), MIPS.lui(s0, 0x8000), MIPS.lui(t3, 0x1F80),
        MIPS.lui(a0, 0x0200), MIPS.lui(a1, 1), MIPS.ori(a1, a1, 16), // the fill's command, and its size: 16 × 1
        MIPS.addiu(t1, t1, 1), MIPS.sw(t1, 0, s0),
        MIPS.sll(a2, t1, 8), MIPS.srl(a2, a2, 8), MIPS.or(a2, a2, a0),
        MIPS.sw(a2, 0x1810, t3), MIPS.sw(zero, 0x1810, t3), MIPS.sw(a1, 0x1810, t3),
        MIPS.beq(zero, zero, -9), MIPS.nop,
    ], size: PS1Bus.biosSize)
}

/// A BIOS image of the wrong size: 1,000 bytes, not 512 KB.
let wrongSizeBIOS = [UInt8](repeating: 0, count: 1000)

/// A BIOS for a recording: `bytes`, at `url` for the command and the job's subtitle.
func traceBIOS(_ bytes: [UInt8] = countingBIOS(), at url: URL = URL(fileURLWithPath: "/Volumes/Console/counting-bios.bin")) -> TraceBIOS {
    TraceBIOS(url: url) { bytes }
}

/// A BIOS whose bytes can't be read: its read throws `TestError.unreadable`.
func unreadableBIOS() -> TraceBIOS {
    TraceBIOS(url: URL(fileURLWithPath: "/Volumes/Console/gone.bin")) { throw TestError.unreadable }
}

/// What a test's fakes throw.
enum TestError: Error, Equatable {
    case unreadable
}

// MARK: - Traces

/// Every record of the trace at `url`.
func records(_ url: URL) throws -> [TraceRecord] {
    try TraceReader(url: url).readAll()
}

/// The header of the trace at `url`.
func header(_ url: URL) throws -> TraceHeader {
    try TraceReader(url: url).header
}

/// Writes `records` as a trace of `granularity` at `url`.
@discardableResult
func writeTrace(_ records: [TraceRecord], granularity: TraceGranularity = .instruction, to url: URL) throws -> URL {
    let writer = try TraceWriter(url: url, header: TraceHeader(granularity: granularity))
    for record in records { try writer.append(record) }
    try writer.finish()
    return url
}

/// An instruction record at `pc` with `word`, after `cycles`.
func instruction(_ pc: UInt32, _ word: UInt32, cycles: UInt64, checksum: UInt64 = 7) -> TraceRecord {
    .instruction(InstructionRecord(pc: pc, word: word, cycles: cycles, registerChecksum: checksum))
}

/// Whether a file is at `url`.
func exists(_ url: URL) -> Bool {
    FileManager.default.fileExists(atPath: url.path)
}

// MARK: - Waiting

/// Waits on the main actor until `condition` holds, for up to `seconds`: the view-models work on tasks
/// of their own. True once it holds, false if it never did, so a regression fails instead of hanging.
@MainActor
func eventually(within seconds: Int = 5, _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now.advanced(by: .seconds(seconds))
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return true
}

/// A gate a scripted recording waits at until the test opens it.
actor Gate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func open() {
        isOpen = true
        for continuation in waiting { continuation.resume() }
        waiting = []
    }
}

// MARK: - A session the tests script

/// A console session the tests script, as the player's tests do: it answers the controls as
/// `ConsoleSession` does — stop finishes every stream with the stopped snapshot — and sends whatever
/// snapshot a test gives it, as frames would. It counts the streams taken.
actor FakeSession: ConsoleSessionControls {
    private(set) var current: ConsoleSessionSnapshot
    private var streams: [AsyncStream<ConsoleSessionSnapshot>.Continuation] = []
    /// How many snapshot streams have been taken.
    private(set) var streamsTaken = 0

    /// A session doing `snapshot`'s state: powered off unless a test says otherwise.
    init(_ snapshot: ConsoleSessionSnapshot = ConsoleSessionSnapshot()) {
        current = snapshot
    }

    func pause() {
        guard current.state == .running else { return }
        current.state = .paused
        current.framesPerSecond = 0
        publish()
    }

    func resume() {
        guard current.state == .paused else { return }
        current.state = .running
        publish()
    }

    func reset() {}

    func stop() {
        current.state = .stopped
        current.framesPerSecond = 0
        publish()
        finishStreams()
    }

    func snapshots() -> AsyncStream<ConsoleSessionSnapshot> {
        streamsTaken += 1
        let (stream, continuation) = AsyncStream.makeStream(of: ConsoleSessionSnapshot.self)
        continuation.yield(current)
        streams.append(continuation)
        return stream
    }

    /// The VRAM a test gives it, built in code; nil, as no console has, until one does.
    private var vram: [UInt16]?
    /// How many times VRAM has been read.
    private(set) var vramReads = 0

    /// VRAM as a test gave it, counted.
    func vramSnapshot() -> [UInt16]? {
        vramReads += 1
        return vram
    }

    /// Gives `vram` from now on: VRAM built in code, or nil, as once the console has stopped.
    func setVRAM(_ vram: [UInt16]?) {
        self.vram = vram
    }

    /// Sends `snapshot` to every stream, as the session does each frame and each change of state.
    func send(_ snapshot: ConsoleSessionSnapshot) {
        current = snapshot
        publish()
    }

    /// Finishes every stream without a stopped snapshot, as a session let go does.
    func finishStreams() {
        for stream in streams { stream.finish() }
        streams = []
    }

    private func publish() {
        for stream in streams { stream.yield(current) }
    }
}

/// A debug snapshot of the design's recording (html/main.html's RECORDED: record 1,000 of istation-run's
/// CPU-check trace) at `frame`, printing `tty`.
func recordedSnapshot(frame: Int = 1, cycles: UInt64 = 19_753, tty: String = "") -> PS1DebugSnapshot {
    PS1DebugSnapshot(
        pc: 3_217_031_752,
        registers: [0, 0, 20235, 8899, 40404, 2_844_222_787, 67, 878_082_202, 0, 1_450_744_508, 3_217_031_772, 86, 0, 0, 0, 0,
                    2_147_549_184, 2_147_483_648, 32, 0, 0, 0, 0, 0, 0, 0, 3_217_031_740, 0, 0, 0, 0, 3_217_031_720],
        hi: 4660, lo: 1_450_744_508, sr: 0, cause: 36, epc: 3_217_031_736,
        cycles: cycles, frame: frame, tty: tty, ttySinceEXE: tty
    )
}

/// A session snapshot in `state` at `frame`, with its instructions run and its debug values.
func sessionSnapshot(_ state: ConsoleSessionSnapshot.State, frame: Int, framesPerSecond: Double = 0, instructions: UInt64,
                     debug: PS1DebugSnapshot? = nil) -> ConsoleSessionSnapshot {
    ConsoleSessionSnapshot(state: state, frame: frame, framesPerSecond: framesPerSecond, instructions: instructions,
                           debugSnapshot: debug ?? recordedSnapshot(frame: frame))
}
#endif
