// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessR3000A
import BusinessSession
import SupportMIPS
import Testing

/// A personal build's trace recording as the session runs it (5f): a console of the recording's own,
/// apart from the player's session, powered on with the BIOS and run frame by frame off the main actor,
/// generic over the tracer its recorder hands in, the recorder told of each frame with the console to
/// read; cancelled between frames or while it finishes, it ends without a report, and a stopped or failed
/// recording is abandoned first. The recorder here counts with its tracer and reads RAM and VRAM, as the Tools
/// pane's writes TraceKit's records: this module never sees TraceKit.
@Suite struct ConsoleRecordingTests {
    @Test func aRecordingRunsItsFramesOnAConsoleOfItsOwnAndReportsThroughItsRecorder() async throws {
        let log = RecordingLog()
        let report = try #require(await ConsoleRecording.run(bios: countingBIOS(), frames: 3, recorder: Counting(log: log)))
        #expect(report.frames == [0, 1, 2], "each frame, in order, after it has run")
        #expect(report.consoleFrames == [1, 2, 3], "the console reads as the frame it has just run")
        #expect(Set(report.ramWords).count == 3, "RAM read through the console's own accessor, moving as the program counts")
        #expect(report.vramSizes == [1024 * 512, 1024 * 512, 1024 * 512], "VRAM read through the console's own accessor too")
        #expect(report.instructions > 0 && report.cycles > report.instructions)
        #expect(report.emulation > .zero)
        #expect(await log.events == ["tracer", "frame 0", "frame 1", "frame 2", "finish"])
    }

    @Test func noFramesStillFinishes() async throws {
        let log = RecordingLog()
        let report = try #require(await ConsoleRecording.run(bios: countingBIOS(), frames: 0, recorder: Counting(log: log)))
        #expect(report.frames.isEmpty && report.instructions == 0)
        #expect(await log.events == ["tracer", "finish"])
    }

    @Test func aBIOSOfTheWrongSizeThrowsPowerOnsErrorAndIsAbandoned() async {
        let log = RecordingLog()
        await #expect(throws: PS1Error.biosSize(1000)) {
            _ = try await ConsoleRecording.run(bios: wrongSizeBIOS, frames: 3, recorder: Counting(log: log))
        }
        #expect(await log.events == ["tracer", "abandon"])
    }

    @Test func whatTheRecorderThrowsEndsTheRecordingAndItIsAbandoned() async {
        let log = RecordingLog()
        await #expect(throws: Planted.failure) {
            _ = try await ConsoleRecording.run(bios: countingBIOS(), frames: 10, recorder: Counting(log: log, failsAt: 1))
        }
        #expect(await log.events == ["tracer", "frame 0", "frame 1", "abandon"])
        await #expect(throws: Planted.failure) {
            _ = try await ConsoleRecording.run(bios: countingBIOS(), frames: 10, recorder: Counting(log: RecordingLog(), failsMakingTracer: true))
        }
    }

    @Test func aCancelledRecordingStopsBetweenFramesPromptlyAndIsAbandoned() async throws {
        let log = RecordingLog()
        let recording = Task { try await ConsoleRecording.run(bios: countingBIOS(), frames: 1_000_000, recorder: Counting(log: log)) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while await log.framesRun < 2, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(1)) }
        recording.cancel()
        let began = ContinuousClock.now
        #expect(try await recording.value == nil, "no report: it was stopped")
        #expect(ContinuousClock.now - began < .seconds(2), "between frames, not at the end of a million")
        let events = await log.events
        #expect(events.last == "abandon")
        #expect(!events.contains("finish"))
        let ran = await log.framesRun
        try await Task.sleep(for: .milliseconds(20))
        #expect(await log.framesRun == ran, "the recording's own task has ended too")
    }

    @Test func aRecordingCancelledWhileItFinishesIsAbandoned() async throws {
        let log = RecordingLog()
        let gate = FinishGate()
        let recording = Task { try await ConsoleRecording.run(bios: countingBIOS(), frames: 2, recorder: Counting(log: log, finishing: gate)) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while await !gate.isWaiting, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(1)) }
        recording.cancel()
        await gate.open()
        #expect(try await recording.value == nil, "finished, but stopped on the way")
        #expect(await log.events == ["tracer", "frame 0", "frame 1", "finish", "abandon"])
    }
}

// MARK: - A recorder that counts

/// A tracer that counts the instructions retired, as `InstructionCounter` and the Tools pane's tracer do.
struct CountingTracer: R3000ATracer {
    static var isEnabled: Bool { true }
    var count: UInt64 = 0
    mutating func retired(_ instruction: RetiredInstruction) { count &+= 1 }
}

/// What the counting recorder reports.
struct CountingReport: Sendable {
    var frames: [Int] = []
    var consoleFrames: [Int] = []
    var ramWords: [UInt32] = []
    var vramSizes: [Int] = []
    var instructions: UInt64 = 0
    var cycles: UInt64 = 0
    var emulation: Duration = .zero
}

/// What the tests' recorders throw.
enum Planted: Error, Equatable {
    case failure
}

/// A recorder over `CountingTracer`: it notes each hook in `log`, reads RAM's first word and VRAM's size
/// after each frame, and can throw at a frame, throw making its tracer, or wait at a gate while it finishes.
struct Counting: ConsoleRecorder {
    let log: RecordingLog
    var failsAt: Int?
    var failsMakingTracer = false
    var finishing: FinishGate?
    private var report = CountingReport()

    init(log: RecordingLog, failsAt: Int? = nil, failsMakingTracer: Bool = false, finishing: FinishGate? = nil) {
        self.log = log
        self.failsAt = failsAt
        self.failsMakingTracer = failsMakingTracer
        self.finishing = finishing
    }

    mutating func makeTracer() async throws -> CountingTracer {
        await log.add("tracer")
        if failsMakingTracer { throw Planted.failure }
        return CountingTracer()
    }

    mutating func ran(frame: Int, of console: RecordingConsole<CountingTracer>) async throws {
        await log.add("frame \(frame)")
        report.frames.append(frame)
        report.consoleFrames.append(console.frame)
        report.ramWords.append(console.withRAM { $0.load(as: UInt32.self) } ?? 0)
        report.vramSizes.append(console.withVRAM { $0.count } ?? 0)
        if frame == failsAt { throw Planted.failure }
    }

    mutating func finish(_ console: RecordingConsole<CountingTracer>, emulation: Duration) async throws -> CountingReport {
        await log.add("finish")
        await finishing?.wait()
        report.instructions = console.tracer?.count ?? 0
        report.cycles = console.debugSnapshot?.cycles ?? 0
        report.emulation = emulation
        return report
    }

    mutating func abandon() async {
        await log.add("abandon")
    }
}

/// The hooks a recording called, in order.
actor RecordingLog {
    private(set) var events: [String] = []

    func add(_ event: String) {
        events.append(event)
    }

    /// Frames reported so far.
    var framesRun: Int { events.filter { $0.hasPrefix("frame ") }.count }
}

/// A gate a recorder's finish waits at until the test opens it.
actor FinishGate {
    private var isOpen = false
    private(set) var isWaiting = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        isWaiting = true
        await withCheckedContinuation { waiting.append($0) }
    }

    func open() {
        isOpen = true
        for continuation in waiting { continuation.resume() }
        waiting = []
    }
}

/// A 512 KB BIOS that counts in t1 forever and stores each count at the start of RAM, so every frame's
/// RAM differs from the last: SR written first, as a BIOS's first instruction writes it.
func countingBIOS() -> [UInt8] {
    makeBIOS([MIPS.mtc0(zero, 12), MIPS.lui(s0, 0x8000), MIPS.addiu(t1, t1, 1), MIPS.sw(t1, 0, s0), MIPS.beq(zero, zero, -3), MIPS.nop])
}
#endif
