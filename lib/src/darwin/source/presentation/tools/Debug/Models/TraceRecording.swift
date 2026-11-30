// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessSession
import DataTracing
import Foundation
import PresentationStyles

/// A recording's steps, in order, as the design's job sheet names them (`Mac-ToolsTraceRunning`).
public enum TraceStep: Int, Sendable, CaseIterable {
    /// "Power on with your BIOS": read it, make the trace files, power the recording's console on.
    case powerOn
    /// "Run N frames", each one's records written as it runs.
    case frames
    /// "Finish the trace files": the last records written, the files closed.
    case finish
}

/// What a finished recording reports, in `istation-run run`'s words: its frames, the instructions the CPU
/// retired, its cycles, and the time the console itself took — not the frame records' checksums — with
/// the instructions per second that makes.
public struct TraceReport: Sendable, Equatable {
    /// Frames run from power-on.
    public let frames: Int
    /// Instructions retired since power-on, traced or not.
    public let instructions: UInt64
    /// The CPU's cycles after the last of them.
    public let cpuCycles: UInt64
    /// Seconds the console spent running its frames.
    public let seconds: Double

    /// A recording's figures.
    public init(frames: Int, instructions: UInt64, cpuCycles: UInt64, seconds: Double) {
        self.frames = frames
        self.instructions = instructions
        self.cpuCycles = cpuCycles
        self.seconds = seconds
    }

    /// The report as `istation-run run` writes its last line, less two things the app's recording isn't
    /// or doesn't have: the tool's "[istation-run]" prefix, and the system clock's cycles, which the
    /// tracing console doesn't offer. "60 frames, 1698623 instructions, 33972213 CPU cycles, 0.012 s
    /// emulating, 136 M instructions/s".
    public var line: String {
        let rate = seconds > 0 ? Double(instructions) / seconds / 1e6 : 0
        return "\(frames) frames, \(instructions) instructions, \(cpuCycles) CPU cycles, \(String(format: "%.3f", seconds)) s emulating, \(Int(rate.rounded())) M instructions/s"
    }
}

/// How a recorder runs a recording, telling the closure it hands in each frame run.
typealias TraceRecordingRun = @Sendable (TraceRecording, @escaping @Sendable (Int) async -> Void) async -> TraceRecordingOutcome

/// What came of one recording.
enum TraceRecordingOutcome: Sendable, Equatable {
    /// Every frame ran and the files are finished.
    case finished(TraceReport)
    /// Its task was cancelled — Stop — and the unfinished files are deleted: a trace can't be resumed.
    case stopped
    /// It failed at a step, saying the call that threw and what it threw; the unfinished files are deleted.
    case failed(TraceStep, String)
}

/// One trace recording, in-process: the person's BIOS on a console of the recording's own — never the
/// player's session — which `session` constructs and runs (`ConsoleRecording`, ADR 0024), for the form's
/// frames with `RecordingTracer`, writing the trace files `istation-run run` writes for the same options,
/// into the folder the app hands in. Nothing starts a process (ADR 0022). Personal builds only (ADR 0026).
struct TraceRecording: Sendable {
    /// The BIOS to power on with.
    let bios: TraceBIOS
    /// The form's options.
    let options: TraceOptions
    /// Where the trace files go; made, with its parents, when it isn't there.
    let folder: URL

    /// Runs the recording off the main actor, telling `progress` each frame run (1 after the first): the
    /// BIOS read and the folder made here, the frames in the session's own task, which checks between
    /// frames whether this task was cancelled — a cancelled recording deletes the files it began and ends
    /// `.stopped`, as does one cancelled while it finished them. A failure deletes them too.
    @concurrent
    func run(progress: @escaping @Sendable (Int) async -> Void) async -> TraceRecordingOutcome {
        let image: [UInt8]
        do {
            image = try bios.read()
        } catch {
            return .failed(.powerOn, Details.threw("TraceBIOS.read()", error))
        }
        guard !Task.isCancelled else { return .stopped }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return .failed(.powerOn, Details.threw("FileManager.createDirectory(at:withIntermediateDirectories:attributes:)", error))
        }
        do {
            let report = try await ConsoleRecording.run(
                bios: image, frames: max(options.frames, 0), recorder: TraceWriting(options: options, folder: folder, progress: progress)
            )
            return report.map { .finished($0) } ?? .stopped
        } catch let failure as TraceWriting.Failure {
            return .failed(failure.step, failure.details)
        } catch {
            // What the session threw itself: the console's power-on, refusing a BIOS of another size.
            return .failed(.powerOn, Details.threw("PS1TracingConsole.powerOn(bios:tracer:)", error))
        }
    }
}

/// What a recording writes as the session runs its console (`ConsoleRecorder`): its trace files, begun
/// before power-on — each noted before it is made, so whatever happens next can take it away again — an
/// instruction record per instruction through `RecordingTracer`, from the frame the form names, a frame
/// record after each frame with its RAM's FNV-1a and its VRAM's (`VRAMChecksum`), and the files
/// finished, exactly as `istation-run run` writes them. A stopped or failed recording's files are deleted.
struct TraceWriting: ConsoleRecorder {
    /// A step that failed: the call that threw and what it threw.
    struct Failure: Error {
        let step: TraceStep
        let details: String
    }

    let options: TraceOptions
    let folder: URL
    /// Told of each frame run.
    let progress: @Sendable (Int) async -> Void
    private var files = Files()
    private var instructions: TraceWriter?
    private var frames: TraceWriter?
    private var start: RecordingStart?

    init(options: TraceOptions, folder: URL, progress: @escaping @Sendable (Int) async -> Void) {
        self.options = options
        self.folder = folder
        self.progress = progress
    }

    mutating func makeTracer() throws -> RecordingTracer {
        let interval = UInt32(clamping: options.fullStateInterval)
        do {
            instructions = try options.recordsInstructions
                ? files.make(TraceOptions.instructionTrace(in: folder), TraceHeader(granularity: .instruction, fullStateInterval: interval))
                : nil
            frames = try options.recordsFrames ? files.make(TraceOptions.frameTrace(in: folder), TraceHeader(granularity: .frame)) : nil
        } catch {
            throw Failure(step: .powerOn, details: Details.threw("TraceWriter(url:header:)", error))
        }
        let start = RecordingStart(isOn: options.traceFrom == 0)
        self.start = start
        return RecordingTracer(writer: instructions, interval: interval, start: start)
    }

    mutating func ran(frame: Int, of console: RecordingConsole<RecordingTracer>) async throws {
        if let failure = console.tracer?.failure {
            throw Failure(step: .frames, details: Details.threw("TraceWriter.append(_:)", failure))
        }
        if let frames {
            let ramChecksum = console.withRAM { ram -> UInt64 in
                var hash = FNV1a64()
                hash.add(bytes: ram)
                return hash.value
            } ?? 0
            // TraceKit's one VRAM checksum, which istation-run takes too.
            let vramChecksum = console.withVRAM(VRAMChecksum.of) ?? 0
            do {
                try frames.append(FrameRecord(frame: UInt64(frame), ramChecksum: ramChecksum, vramChecksum: vramChecksum, audioChecksum: 0))
            } catch {
                throw Failure(step: .frames, details: Details.threw("TraceWriter.append(_:)", error))
            }
        }
        // The instruction trace starts with the frame the form names: on before that frame runs.
        if frame + 1 == options.traceFrom { start?.isOn = true }
        await progress(frame + 1)
    }

    mutating func finish(_ console: RecordingConsole<RecordingTracer>, emulation: Duration) throws -> TraceReport {
        do {
            try instructions?.finish()
            try frames?.finish()
        } catch {
            throw Failure(step: .finish, details: Details.threw("TraceWriter.finish()", error))
        }
        let seconds = Double(emulation.components.seconds) + Double(emulation.components.attoseconds) / 1e18
        return TraceReport(
            frames: max(options.frames, 0), instructions: console.tracer?.count ?? 0,
            cpuCycles: console.debugSnapshot?.cycles ?? 0, seconds: seconds
        )
    }

    mutating func abandon() {
        files.discard()
    }
}

/// The trace files a recording has begun, so a stop or a failure can delete them.
private struct Files {
    private var made: [(url: URL, writer: TraceWriter?)] = []

    /// A writer for a new trace at `url`, noted before it is made: a writer that fails may still have
    /// left its file.
    mutating func make(_ url: URL, _ header: TraceHeader) throws -> TraceWriter {
        made.append((url, nil))
        let writer = try TraceWriter(url: url, header: header)
        made[made.count - 1].writer = writer
        return writer
    }

    /// Closes and deletes every file begun: unfinished, it is no trace.
    func discard() {
        for (url, writer) in made {
            try? writer?.finish()
            try? FileManager.default.removeItem(at: url)
        }
    }
}
#endif
