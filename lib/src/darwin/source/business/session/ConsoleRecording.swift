// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessR3000A

/// What a personal build's trace recording does with the console `ConsoleRecording` runs for it: the
/// tracer the console powers on with, what it writes after each frame, and how it finishes or takes away
/// what it began. The recorder is the Tools pane's (`tools`), which writes TraceKit's records: this module
/// never imports TraceKit, so `PS1Core` carries none of it into an App Store build (ADR 0026). Every hook
/// runs in the recording's own task, off the main actor, one at a time — the recorder is sent there, and
/// its type with it (`SendableMetatype`). Personal builds only.
public protocol ConsoleRecorder: SendableMetatype {
    /// The tracer the recording's console runs with: a concrete type, so the core's call per
    /// instruction is a direct one (ADR 0015).
    associatedtype Tracer: R3000ATracer
    /// What a finished recording reports, carried out of the recording's task.
    associatedtype Report: Sendable

    /// The tracer to power on with, asked once, before power-on: where the recorder begins its files.
    /// What it throws ends the recording, which is then abandoned.
    mutating func makeTracer() async throws -> Tracer
    /// Frame `frame`, counted from 0, has run; `console` reads the console between frames. What it throws
    /// ends the recording, which is then abandoned.
    mutating func ran(frame: Int, of console: RecordingConsole<Tracer>) async throws
    /// Every frame has run, in `emulation` of the console's own time — the recorder's work between frames
    /// not counted: finish what was begun and report. What it throws ends the recording, abandoned.
    mutating func finish(_ console: RecordingConsole<Tracer>, emulation: Duration) async throws -> Report
    /// The recording was stopped or failed: take away what it began.
    mutating func abandon() async
}

/// A recording's console as its recorder reads it between frames — its frame, its tracer, its debug
/// values, its RAM and its VRAM — never its controls: `ConsoleRecording` alone powers it on and runs it.
public struct RecordingConsole<Tracer: R3000ATracer> {
    private let console: PS1TracingConsole<Tracer>

    init(_ console: PS1TracingConsole<Tracer>) {
        self.console = console
    }

    /// Vertical blanks since power-on: the frame just run, counting from 1.
    public var frame: Int { console.frame }
    /// The tracer as it stands after the instructions so far: a copy, whose references are the console's
    /// own (`PS1TracingConsole.tracer`).
    public var tracer: Tracer? { console.tracer }
    /// The console's registers, cycles, frame and TTY.
    public var debugSnapshot: PS1DebugSnapshot? { console.debugSnapshot }

    /// Guest RAM's 2 MB, read-only, for a frame record's checksum (`PS1TracingConsole.withRAM(_:)`).
    public func withRAM<Result>(_ body: (UnsafeRawBufferPointer) throws -> Result) rethrows -> Result? {
        try console.withRAM(body)
    }

    /// VRAM's 1024 × 512 halfwords, read-only, for a frame record's VRAM checksum
    /// (`PS1TracingConsole.withVRAM(_:)`).
    public func withVRAM<Result>(_ body: (UnsafeBufferPointer<UInt16>) throws -> Result) rethrows -> Result? {
        try console.withVRAM(body)
    }
}

/// A personal build's trace recording: a `PS1TracingConsole` of the recording's own — apart from the
/// player's session, which it never touches (decided 2026-11-22) — powered on with the person's BIOS and
/// run for its frames as fast as it goes, off the main actor in a task this module owns, its recorder told
/// of each frame. The apps run a console only through this module (ADR 0024): a recording too. Nothing
/// starts a process (ADR 0022). Personal builds only (ADR 0026).
public enum ConsoleRecording {
    /// Runs `recorder`'s recording of `frames` frames from power-on with `bios`, the person's 512 KB
    /// image, in a detached task that the caller's cancellation cancels — Stop. It checks between frames,
    /// and again before and after the recorder finishes, so a stop lands within a frame. Returns the
    /// recorder's report once every frame has run and it has finished; nil once stopped. Throws what
    /// power-on threw (`PS1Error`, a BIOS of another size) or what the recorder threw. Stopped, failed
    /// or thrown, the recorder abandons what it began first.
    public static func run<Recorder: ConsoleRecorder>(bios: [UInt8], frames: Int, recorder: sending Recorder) async throws -> Recorder.Report? {
        let task = Task.detached(priority: .userInitiated) { () async throws -> Recorder.Report? in
            var recorder = recorder
            do {
                return try await record(bios: bios, frames: max(frames, 0), with: &recorder)
            } catch {
                await recorder.abandon()
                throw error
            }
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    /// The recording itself, in its task: nil, abandoned, once its task is cancelled.
    private static func record<Recorder: ConsoleRecorder>(bios: [UInt8], frames: Int, with recorder: inout Recorder) async throws -> Recorder.Report? {
        let tracer = try await recorder.makeTracer()
        let console = PS1TracingConsole<Recorder.Tracer>()
        try console.powerOn(bios: bios, tracer: tracer)
        let reading = RecordingConsole(console)
        // Only the console's own time counts toward the recording's rate, as istation-run counts it.
        var emulation = Duration.zero
        for frame in 0..<frames {
            guard !Task.isCancelled else {
                await recorder.abandon()
                return nil
            }
            let began = ContinuousClock.now
            console.runFrame()
            emulation += ContinuousClock.now - began
            try await recorder.ran(frame: frame, of: reading)
        }
        guard !Task.isCancelled else {
            await recorder.abandon()
            return nil
        }
        let report = try await recorder.finish(reading, emulation: emulation)
        guard !Task.isCancelled else {
            await recorder.abandon()
            return nil
        }
        return report
    }
}
#endif
