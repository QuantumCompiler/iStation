// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessR3000A
import DataTracing
import Foundation
@testable import PresentationTools
import SupportSandbox
import Testing

/// One recording, run in-process on a tracing console of its own over a BIOS image built in code, as
/// `istation-run run` records one: TraceKit's instruction records with a full state at the interval, a
/// frame record each frame with RAM's and VRAM's checksums, and the run's report in the tool's words.
/// Every file is in a `Sandbox`.
@Suite("Trace recording") struct TraceRecordingTests {
    let sandbox: Sandbox
    let folder: URL

    init() throws {
        sandbox = try Sandbox()
        folder = sandbox.url("Traces")
    }

    func record(_ options: TraceOptions, bios: TraceBIOS = traceBIOS(), in folder: URL? = nil) async -> TraceRecordingOutcome {
        await TraceRecording(bios: bios, options: options, folder: folder ?? self.folder).run { _ in }
    }

    @Test("A recording writes TraceKit's instruction records from the reset vector, with a full state at the interval")
    func itWritesInstructionRecords() async throws {
        let outcome = await record(TraceOptions(frames: 2, fullStateInterval: 10, recordsFrames: false))
        guard case .finished(let report) = outcome else { Issue.record("\(outcome)"); return }
        let trace = TraceOptions.instructionTrace(in: folder)
        #expect(try header(trace) == TraceHeader(granularity: .instruction, fullStateInterval: 10))
        let all = try records(trace)
        guard case .instruction(let first)? = all.first else { Issue.record("no instruction record first"); return }
        #expect(first.pc == 0xBFC0_0000)
        #expect(first.word == countingBIOS()[0..<4].reversed().reduce(0) { $0 << 8 | UInt32($1) })
        let instructions = all.compactMap { if case .instruction(let record) = $0 { record } else { nil } }
        #expect(UInt64(instructions.count) == report.instructions)
        #expect(all.count == instructions.count + instructions.count / 10)
        // Each full state follows its tenth instruction record and carries that record's checksum.
        for (index, record) in all.enumerated() {
            guard case .fullState(let state) = record else { continue }
            #expect((index + 1) % 11 == 0)
            guard case .instruction(let before) = all[index - 1] else { Issue.record("a full state after a full state"); continue }
            #expect(state.registerChecksum == before.registerChecksum)
            #expect(state.pc == before.pc && state.cycles == before.cycles)
        }
        #expect(report.cpuCycles == instructions.last?.cycles)
        #expect(!exists(TraceOptions.frameTrace(in: folder)))
    }

    @Test("A recording writes a frame record each frame, numbered from 0, its RAM checksum moving as RAM does")
    func itWritesFrameRecords() async throws {
        let outcome = await record(TraceOptions(frames: 3, recordsInstructions: false))
        guard case .finished = outcome else { Issue.record("\(outcome)"); return }
        let trace = TraceOptions.frameTrace(in: folder)
        #expect(try header(trace).granularity == .frame)
        let frames = try records(trace).compactMap { if case .frame(let record) = $0 { record } else { nil } }
        #expect(frames.map(\.frame) == [0, 1, 2])
        #expect(Set(frames.map(\.ramChecksum)).count == 3)
        // The image draws nothing: VRAM's checksum is a zeroed VRAM's (FNV-1a over 1 MB of zeros), not 0.
        #expect(frames.allSatisfy { $0.vramChecksum == 0xA967_7706_9D62_2325 && $0.audioChecksum == 0 })
        #expect(!exists(TraceOptions.instructionTrace(in: folder)))
    }

    @Test("A recording's frame records are istation-run's: each frame's RAM and VRAM checksums a PS1Machine's over the same image")
    func itsFrameRecordsAreIstationRuns() async throws {
        let bios = drawingBIOS(), frames = 3
        guard case .finished = await record(TraceOptions(frames: frames, recordsInstructions: false), bios: traceBIOS(bios)) else {
            Issue.record("the recording failed"); return
        }
        // istation-run's run over the same image: PS1Machine, and after each frame a record of RAM's FNV-1a
        // and VRAM's checksum from the GPU's own `withVRAM`.
        let machine = try PS1Machine(bios: bios, tracer: NoTracer())
        var expected: [TraceRecord] = []
        for frame in 0..<frames {
            machine.runFrame()
            let ram = machine.bus.withRAM { ram in var hash = FNV1a64(); hash.add(bytes: ram); return hash.value }
            let vram = machine.bus.gpu.withVRAM(VRAMChecksum.of)
            expected.append(.frame(FrameRecord(frame: UInt64(frame), ramChecksum: ram, vramChecksum: vram, audioChecksum: 0)))
        }
        let recorded = try records(TraceOptions.frameTrace(in: folder))
        #expect(recorded == expected)
        let vramChecksums = recorded.compactMap { if case .frame(let record) = $0 { record.vramChecksum } else { nil } }
        #expect(Set(vramChecksums).count == frames, "the image fills VRAM with its count: each frame's VRAM differs")
    }

    @Test("The same image recorded twice writes the same traces")
    func recordingsAreRepeatable() async throws {
        let again = sandbox.url("Again")
        let options = TraceOptions(frames: 2, fullStateInterval: 100)
        guard case .finished = await record(options), case .finished = await record(options, in: again) else {
            Issue.record("a recording failed"); return
        }
        #expect(try TraceDiff.firstDivergence(TraceOptions.instructionTrace(in: folder), TraceOptions.instructionTrace(in: again)) == nil)
        #expect(try TraceDiff.firstDivergence(TraceOptions.frameTrace(in: folder), TraceOptions.frameTrace(in: again)) == nil)
    }

    @Test("A later start traces only from its frame on: the whole run's last records, while the frame trace keeps every frame")
    func aLaterStart() async throws {
        let later = sandbox.url("Later")
        guard case .finished(let whole) = await record(TraceOptions(frames: 2, fullStateInterval: 0)),
              case .finished(let fromOne) = await record(TraceOptions(frames: 2, fullStateInterval: 0, traceFrom: 1), in: later) else {
            Issue.record("a recording failed"); return
        }
        let all = try records(TraceOptions.instructionTrace(in: folder))
        let tail = try records(TraceOptions.instructionTrace(in: later))
        #expect(!tail.isEmpty && tail.count < all.count)
        #expect(Array(all.suffix(tail.count)) == tail)
        #expect(fromOne.instructions == whole.instructions)
        #expect(try records(TraceOptions.frameTrace(in: later)).count == 2)
    }

    @Test("A start past the last frame leaves the instruction trace its header alone")
    func aStartPastTheEnd() async throws {
        guard case .finished = await record(TraceOptions(frames: 1, recordsFrames: false, traceFrom: 5)) else { Issue.record("failed"); return }
        #expect(try records(TraceOptions.instructionTrace(in: folder)).isEmpty)
    }

    @Test("The report is istation-run's run line, its counts the recording's")
    func theReport() async throws {
        guard case .finished(let report) = await record(TraceOptions(frames: 2, recordsFrames: false)) else { Issue.record("failed"); return }
        #expect(report.frames == 2)
        #expect(report.instructions > 0 && report.cpuCycles > report.instructions)
        let pattern = #/^2 frames, (\d+) instructions, (\d+) CPU cycles, \d+\.\d{3} s emulating, \d+ M instructions/s$/#
        let match = try #require(report.line.wholeMatch(of: pattern))
        #expect(UInt64(match.1) == report.instructions)
        #expect(UInt64(match.2) == report.cpuCycles)
    }

    @Test("The folder is made when it isn't there, its parents too")
    func theFolderIsMade() async throws {
        let nested = sandbox.url("Deep/Down/Traces")
        guard case .finished = await record(TraceOptions(frames: 1), in: nested) else { Issue.record("failed"); return }
        #expect(exists(TraceOptions.instructionTrace(in: nested)) && exists(TraceOptions.frameTrace(in: nested)))
    }

    @Test("Each frame run is reported, in order, after it has run")
    func eachFrameIsReported() async {
        let seen = Frames()
        _ = await TraceRecording(bios: traceBIOS(), options: TraceOptions(frames: 3, recordsInstructions: false), folder: folder).run { await seen.add($0) }
        #expect(await seen.all == [1, 2, 3])
    }

    @Test("A BIOS of the wrong size fails at power-on with what the console threw, and leaves no file")
    func aWrongSizeBIOS() async {
        let outcome = await record(TraceOptions(), bios: traceBIOS(wrongSizeBIOS))
        #expect(outcome == .failed(.powerOn, "PS1TracingConsole.powerOn(bios:tracer:) threw PS1Error.biosSize(1000)"))
        #expect(!exists(TraceOptions.instructionTrace(in: folder)) && !exists(TraceOptions.frameTrace(in: folder)))
    }

    @Test("A BIOS that can't be read fails at power-on, naming the read")
    func anUnreadableBIOS() async {
        #expect(await record(TraceOptions(), bios: unreadableBIOS()) == .failed(.powerOn, "TraceBIOS.read() threw TestError.unreadable"))
    }

    @Test("A folder that can't be made fails at power-on, naming the call")
    func aFolderThatCantBeMade() async throws {
        try sandbox.write("not a folder", to: "Traces")
        let outcome = await record(TraceOptions())
        guard case .failed(.powerOn, let details) = outcome else { Issue.record("\(outcome)"); return }
        #expect(details.hasPrefix("FileManager.createDirectory(at:withIntermediateDirectories:attributes:) threw "))
    }

    @Test("A recording stopped between frames deletes the files it had begun, and says it stopped")
    func aStoppedRecording() async throws {
        let options = TraceOptions(frames: 100_000)
        let started = Frames()
        let folder = self.folder
        let recording = Task {
            await TraceRecording(bios: traceBIOS(), options: options, folder: folder).run { await started.add($0) }
        }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while await started.all.count < 2, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(1)) }
        #expect(exists(TraceOptions.instructionTrace(in: folder)) && exists(TraceOptions.frameTrace(in: folder)))
        recording.cancel()
        #expect(await recording.value == .stopped)
        #expect(!exists(TraceOptions.instructionTrace(in: folder)) && !exists(TraceOptions.frameTrace(in: folder)))
    }
}

/// The frames a recording reported, in order.
actor Frames {
    private(set) var all: [Int] = []

    func add(_ frame: Int) {
        all.append(frame)
    }
}
#endif
