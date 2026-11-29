// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import Foundation
import Observation
import PresentationStyles

/// The Tools pane's Trace tab, as the design's `Mac-ToolsTraceRunning` and `Mac-ToolsTraceDone` draw it:
/// a form mirroring `istation-run run`'s options, the same run as the Terminal command the tool takes,
/// and Record, which records in-process as a job — power on with the person's BIOS, run the frames, finish
/// the trace files — on a tracing console of the recording's own, never the player's session. Stop ends
/// it and deletes the unfinished files, since a trace can't be resumed (decided 2026-11-22); a finished
/// recording's report stays on the tab as the last recording.
///
/// The app hands in where the traces go (its own Traces folder, or one chosen in Settings › Personal),
/// the home folder its paths are written from, and the BIOS: nothing here locates a folder or file of the
/// person's. Nothing starts a process (ADR 0022). Personal builds only (ADR 0026).
@MainActor
@Observable
public final class TraceRecorderViewModel {
    /// Where the recording stands: each visibly different state of its sheet.
    public enum State: Equatable, Sendable {
        /// No recording shows.
        case idle
        /// Recording, on `TraceStep`.
        case running(TraceStep)
        /// Finished: every frame recorded, the files closed, its report the sheet's output.
        case done(TraceReport)
        /// It failed at `TraceStep`; `details` names the call that threw and what it threw. Nothing is kept.
        case failed(TraceStep, details: String)
        /// The person stopped it after `atFrame` frames; its files are deleted.
        case stopped(atFrame: Int)
    }

    /// Where the recording stands.
    public private(set) var state: State = .idle
    /// The form: what the next recording records.
    public private(set) var options: TraceOptions
    /// Where traces go — the app's own Traces folder, or the one chosen in Settings › Personal — made
    /// when a recording starts, if it isn't there. A recording keeps the folder it started with.
    public var folder: URL
    /// The BIOS to record with, as the library keeps it; nil while none is kept, and Record is off.
    public var bios: TraceBIOS?
    /// The home folder the command writes its paths from, as `$HOME`; nil writes every path as it is.
    public let home: URL?
    /// Frames the running recording has run.
    public private(set) var frame = 0
    /// The last finished recording's report, kept on the tab once its sheet closes; nil until one finishes.
    public private(set) var lastReport: TraceReport?

    /// The options of the recording that shows, as they were at Record.
    @ObservationIgnored private var recording = TraceOptions()
    /// The folder it records into, as it was at Record.
    @ObservationIgnored private var recordingFolder: URL
    /// The BIOS's file name it records with.
    @ObservationIgnored private var recordingBIOS = ""
    /// The step a stopped recording was on.
    @ObservationIgnored private var stoppedStep = TraceStep.frames
    /// Which recording is current: a stop or another Record moves it on, and a recording whose number
    /// has passed changes nothing more.
    @ObservationIgnored private var generation = 0
    /// The recording now running, or the last one.
    @ObservationIgnored private var work: Task<Void, Never>?
    /// Runs a recording: `TraceRecording`'s own, or a preview's, which writes no file.
    @ObservationIgnored private let run: TraceRecordingRun

    /// A recorder writing into `folder`, writing its command's paths from `home`, recording with `bios`,
    /// its form set to `options` — the design's by default.
    public convenience init(folder: URL, home: URL?, bios: TraceBIOS?, options: TraceOptions = TraceOptions()) {
        self.init(folder: folder, home: home, bios: bios, options: options) { recording, progress in
            await recording.run(progress: progress)
        }
    }

    /// A recorder whose recordings `run` runs: the previews' way to show a recording's states without
    /// writing a file, and the tests' to hold one at a step.
    init(folder: URL, home: URL?, bios: TraceBIOS?, options: TraceOptions, run: @escaping TraceRecordingRun) {
        self.folder = folder
        self.home = home
        self.bios = bios
        self.options = options
        self.run = run
        recordingFolder = folder
    }

    deinit {
        work?.cancel()
    }

    // MARK: - The form

    /// Frames to run, at least 0.
    public func setFrames(_ frames: Int) {
        options.frames = max(frames, 0)
    }

    /// Whether the instruction trace is written.
    public func setRecordsInstructions(_ on: Bool) {
        options.recordsInstructions = on
    }

    /// A full state every so many instructions, at least 0, which writes none.
    public func setFullStateInterval(_ interval: Int) {
        options.fullStateInterval = max(interval, 0)
    }

    /// Whether the frame trace is written.
    public func setRecordsFrames(_ on: Bool) {
        options.recordsFrames = on
    }

    /// The frame the instruction trace starts at, at least 0.
    public func setTraceFrom(_ frame: Int) {
        options.traceFrom = max(frame, 0)
    }

    // MARK: - Intents

    /// Records with the form's options: Record, and ⇧⌘R's Record a Trace…. Nothing unless `canRecord`.
    public func record() {
        guard canRecord else { return }
        start()
    }

    /// Stops the running recording where it is: its files are deleted, as a trace can't be resumed. Stop,
    /// ⌘. and Escape while it runs. Nothing unless a recording runs.
    public func stop() {
        guard case .running(let step) = state else { return }
        generation += 1
        work?.cancel()
        stoppedStep = step
        state = .stopped(atFrame: frame)
    }

    /// Closes a stopped or failed recording's sheet: Close. Nothing while one runs or once one is done.
    public func close() {
        switch state {
        case .failed, .stopped: state = .idle
        case .idle, .running, .done: break
        }
    }

    /// Closes a finished recording's sheet, its report kept as the last recording: Done.
    public func finish() {
        guard case .done = state else { return }
        state = .idle
    }

    /// Does what the job sheet's button `action` says; Record Again records afresh with the form as it is.
    public func perform(_ action: JobPresentation.Action) {
        switch action.role {
        case .stop: stop()
        case .close: close()
        case .finish: finish()
        case .retry:
            guard !isRunning, inputsAllowRecording else { return }
            start()
        }
    }

    /// The sheet was closed without a button: a running recording stops, a done one finishes, any other closes.
    public func dismiss() {
        switch state {
        case .running: stop()
        case .done: finish()
        case .idle, .failed, .stopped: close()
        }
    }

    // MARK: - What the tab and the sheet show

    /// Whether Record records now: no sheet shows, a BIOS is kept, and the form asks for frames and at
    /// least one trace.
    public var canRecord: Bool {
        state == .idle && inputsAllowRecording
    }

    /// Whether a recording is under way.
    public var isRunning: Bool {
        if case .running = state { return true }
        return false
    }

    /// Whether the job sheet shows. It reads only the state, which changes once a step, so what reads it
    /// isn't redrawn every frame recorded.
    public var isShowingJob: Bool { state != .idle }

    /// The same run from Terminal, as `istation-run run` takes it; nil while no BIOS is kept.
    public var command: String? {
        bios.map { options.command(bios: $0.url, folder: folder, home: home) }
    }

    /// The frame trace's command from Terminal, `istation-run frames` over it, which needs no BIOS; nil
    /// while the form writes no frame trace.
    public var framesCommand: String? {
        options.framesCommand(folder: folder, home: home)
    }

    /// Where traces go, as the design writes a folder: from "~" inside the home folder.
    public var folderShown: String {
        Folders.shown(folder.standardized.path, home: home?.standardized.path)
    }

    /// The last recording's report, in `istation-run run`'s words; nil until one finishes.
    public var lastRecording: String? {
        lastReport?.line
    }

    /// The job sheet's contents; nil while no recording shows.
    public var job: JobPresentation? {
        let current: Int
        let stepState: JobPresentation.StepState
        switch state {
        case .idle: return nil
        case .running(let step): (current, stepState) = (step.rawValue, .running)
        case .done: (current, stepState) = (TraceStep.allCases.count, .done)
        case .failed(let step, _): (current, stepState) = (step.rawValue, .failed)
        case .stopped: (current, stepState) = (stoppedStep.rawValue, .stopped)
        }
        let total = recording.frames
        let shown = min(frame, total)
        let ranFrames = current >= TraceStep.frames.rawValue
        let steps = [
            JobPresentation.Step(ToolsText.powerOn, detail: recordingBIOS),
            JobPresentation.Step(ToolsText.run(total), detail: ranFrames ? ToolsText.frames(shown, of: total) : nil),
            JobPresentation.Step(ToolsText.finish, detail: recording.files(in: recordingFolder).map(\.lastPathComponent).joined(separator: ", ")),
        ]
        var progress: JobPresentation.Progress?
        if state == .running(.frames) {
            progress = JobPresentation.Progress(.count(shown, of: total), label: ToolsText.framesRecorded, text: ToolsText.frame(shown, of: total))
        }
        return JobPresentation(
            title: ToolsText.recordingATrace, subtitle: ToolsText.to(Folders.shown(recordingFolder.standardized.path, home: home?.standardized.path)),
            steps: steps.reaching(current, as: stepState), progress: progress, summary: summary, output: output, actions: actions
        )
    }

    /// The line on what came of the recording.
    private var summary: JobPresentation.Summary? {
        switch state {
        case .idle, .running, .done: nil
        case .stopped(let frame): JobPresentation.Summary(ToolsText.stopped(atFrame: frame), tone: .warning)
        case .failed: JobPresentation.Summary(ToolsText.couldntRecord, tone: .danger)
        }
    }

    /// The exact text under the steps: the report once done, the call that threw once failed.
    private var output: String? {
        switch state {
        case .done(let report): report.line
        case .failed(_, let details): details
        case .idle, .running, .stopped: nil
        }
    }

    /// The sheet's buttons in each state.
    private var actions: [JobPresentation.Action] {
        switch state {
        case .idle: []
        case .running: [JobPresentation.Action(ToolsText.stop, role: .stop)]
        case .done: [JobPresentation.Action(ToolsText.done, role: .finish)]
        case .failed, .stopped: [JobPresentation.Action(ToolsText.close, role: .close), JobPresentation.Action(ToolsText.recordAgain, role: .retry)]
        }
    }

    /// Whether the BIOS and the form allow a recording, whatever shows.
    private var inputsAllowRecording: Bool {
        bios != nil && options.frames > 0 && (options.recordsInstructions || options.recordsFrames)
    }

    // MARK: - The recording

    /// Starts a recording with the form as it is. A recording after another starts once the one before
    /// has ended — a stopped one's files deleted — so nothing of it can touch this one's files.
    private func start() {
        guard let bios else { return }
        generation += 1
        let run = generation
        recording = options
        recordingFolder = folder
        recordingBIOS = bios.fileName
        frame = 0
        state = .running(.powerOn)
        let recording = TraceRecording(bios: bios, options: options, folder: folder)
        let files = options.files(in: folder)
        let previous = work
        let runRecording = self.run
        work = Task { [weak self] in
            await previous?.value
            let outcome = await runRecording(recording) { [weak self] frame in await self?.ran(frame, of: run) }
            self?.ended(run, outcome, files: files)
        }
    }

    /// Recording `run` has run `frame` frames.
    private func ran(_ frame: Int, of run: Int) {
        guard run == generation else { return }
        self.frame = frame
        let step: TraceStep = frame >= recording.frames ? .finish : .frames
        if state != .running(step) { state = .running(step) }
    }

    /// Recording `run`, which writes `files`, came to `outcome`. One that is no longer current was stopped:
    /// a Stop that landed after its last check finds it finished all the same, so its finished files are
    /// deleted here, as the stopped sheet says — before any recording after it starts, which waits for
    /// this one to end — and it is no last recording.
    private func ended(_ run: Int, _ outcome: TraceRecordingOutcome, files: [URL]) {
        guard run == generation else {
            if case .finished = outcome {
                for file in files { try? FileManager.default.removeItem(at: file) }
            }
            return
        }
        switch outcome {
        case .finished(let report):
            lastReport = report
            state = .done(report)
        case .stopped:
            state = .stopped(atFrame: frame)
        case .failed(let step, let details):
            state = .failed(step, details: details)
        }
    }

    /// Waits until the current recording, and every one before it, has ended; the tests' way to know.
    func settled() async {
        while let current = work {
            await current.value
            if work == current { return }
        }
    }
}
#endif
