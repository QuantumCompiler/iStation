// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import DataTracing
import Foundation
import PresentationStyles
@testable import PresentationTools
import SupportSandbox
import Testing

/// The Trace tab: its form, the same run as a Terminal command, and a recording as a job — its steps, its
/// progress, Stop deleting the unfinished files, a failure, and what the tab keeps once the sheet closes —
/// over BIOS images built in code and trace folders inside a `Sandbox`.
@MainActor
@Suite("Trace recorder") struct TraceRecorderViewModelTests {
    let sandbox: Sandbox
    let folder: URL

    init() throws {
        sandbox = try Sandbox()
        folder = sandbox.url("Library/Application Support/local.istation.macos.personal/Traces")
    }

    /// A recorder writing into the sandbox's Traces folder, the sandbox standing in for the home folder.
    func recorder(bios: TraceBIOS? = traceBIOS(), options: TraceOptions = TraceOptions()) -> TraceRecorderViewModel {
        TraceRecorderViewModel(folder: folder, home: sandbox.root, bios: bios, options: options)
    }

    /// A recorder that has recorded `frames` frames, both traces, and closed nothing yet.
    func recorded(frames: Int = 2) async -> TraceRecorderViewModel {
        let recorder = recorder(options: TraceOptions(frames: frames, fullStateInterval: 100))
        recorder.record()
        await recorder.settled()
        return recorder
    }

    /// A recorder whose long recording has run at least `frames` frames, still running.
    func running(atLeast frames: Int = 1) async -> TraceRecorderViewModel {
        let recorder = recorder(options: TraceOptions(frames: 100_000))
        recorder.record()
        #expect(await eventually { recorder.frame >= frames })
        return recorder
    }

    // MARK: The form and the command

    @Test("A new recorder shows no sheet, the design's form, the command and where it saves")
    func aNewRecorder() {
        let recorder = recorder()
        #expect(recorder.state == .idle)
        #expect(recorder.job == nil && !recorder.isShowingJob && !recorder.isRunning)
        #expect(recorder.options == TraceOptions())
        #expect(recorder.canRecord)
        #expect(recorder.folderShown == "~/Library/Application Support/local.istation.macos.personal/Traces")
        #expect(recorder.command == TraceOptions().command(bios: URL(fileURLWithPath: "/Volumes/Console/counting-bios.bin"), folder: folder, home: sandbox.root))
        #expect(recorder.command?.contains(#"--instructions "$HOME/Library/Application Support/local.istation.macos.personal/Traces/cpu.trace""#) == true)
        #expect(recorder.lastRecording == nil)
    }

    @Test("Each field of the form changes the options and the command; a number below 0 is 0")
    func theFormsFields() {
        let recorder = recorder()
        recorder.setFrames(600)
        recorder.setFullStateInterval(0)
        recorder.setTraceFrom(540)
        recorder.setRecordsFrames(false)
        #expect(recorder.options == TraceOptions(frames: 600, fullStateInterval: 0, recordsFrames: false, traceFrom: 540))
        #expect(recorder.command?.hasSuffix(#"/Traces/cpu.trace" --trace-from 540"#) == true)
        recorder.setRecordsInstructions(false)
        recorder.setRecordsFrames(true)
        #expect(recorder.command?.contains("--instructions") == false)
        recorder.setFrames(-5)
        recorder.setFullStateInterval(-1)
        recorder.setTraceFrom(-2)
        #expect(recorder.options.frames == 0 && recorder.options.fullStateInterval == 0 && recorder.options.traceFrom == 0)
    }

    @Test("Record is off with no BIOS, with no frames, or with neither trace; with no BIOS there is no command")
    func whenRecordIsOff() {
        #expect(!recorder(bios: nil).canRecord)
        #expect(recorder(bios: nil).command == nil)
        #expect(!recorder(options: TraceOptions(frames: 0)).canRecord)
        #expect(!recorder(options: TraceOptions(recordsInstructions: false, recordsFrames: false)).canRecord)
        #expect(recorder(options: TraceOptions(recordsInstructions: false)).canRecord)
    }

    @Test("A folder or BIOS handed in later is the command's and the next recording's")
    func aFolderHandedInLater() {
        let recorder = recorder(bios: nil)
        recorder.bios = traceBIOS(at: sandbox.url("Documents/Console/mine.bin"))
        recorder.folder = URL(fileURLWithPath: "/Volumes/Scratch/Traces", isDirectory: true)
        #expect(recorder.folderShown == "/Volumes/Scratch/Traces")
        #expect(recorder.command?.hasPrefix(#".build/release/istation-run run --bios "$HOME/Documents/Console/mine.bin" --frames 60 --instructions "/Volumes/Scratch/Traces/cpu.trace""#) == true)
        #expect(recorder.framesCommand == #".build/release/istation-run frames "/Volumes/Scratch/Traces/frames.trace""#)
    }

    @Test("The frame trace's command shows while the form writes a frame trace, with or without a BIOS")
    func theFramesCommand() {
        let recorder = recorder(bios: nil)
        #expect(recorder.framesCommand == #".build/release/istation-run frames "$HOME/Library/Application Support/local.istation.macos.personal/Traces/frames.trace""#)
        recorder.setRecordsFrames(false)
        #expect(recorder.framesCommand == nil)
    }

    // MARK: Recording

    @Test("A recording of a code-built image writes TraceKit's traces into the folder, as the form asks")
    func aRecordingWritesTraces() async throws {
        let recorder = await recorded(frames: 2)
        guard case .done(let report) = recorder.state else { Issue.record("\(recorder.state)"); return }
        let instructions = try records(TraceOptions.instructionTrace(in: folder))
        #expect(try header(TraceOptions.instructionTrace(in: folder)) == TraceHeader(granularity: .instruction, fullStateInterval: 100))
        #expect(instructions.count == Int(report.instructions) + Int(report.instructions) / 100)
        #expect(try records(TraceOptions.frameTrace(in: folder)).count == 2)
    }

    @Test("While it powers on and runs, the sheet shows the design's steps, the frames recorded and Stop")
    func theRunningSheet() async throws {
        let recorder = await running(atLeast: 1)
        let frame = recorder.frame
        let job = try #require(recorder.job)
        #expect(job.title == "Recording a trace")
        #expect(job.subtitle == "To ~/Library/Application Support/local.istation.macos.personal/Traces · personal build")
        #expect(job.steps.map(\.name) == ["Power on with your BIOS", "Run 100,000 frames", "Finish the trace files"])
        #expect(job.steps.map(\.detail) == ["counting-bios.bin", "\(Figures.grouped(frame)) of 100,000", "cpu.trace, frames.trace"])
        #expect(job.steps.map(\.state) == [.done, .running, .pending])
        #expect(job.progress == JobPresentation.Progress(.count(frame, of: 100_000), label: "Frames recorded", text: "Frame \(Figures.grouped(frame)) of 100,000"))
        #expect(job.actions == [JobPresentation.Action("Stop", role: .stop)])
        #expect(recorder.isRunning && recorder.isShowingJob && !recorder.canRecord)
        recorder.stop()
        await recorder.settled()
    }

    @Test("Before its first frame the recording is powering on, the frames' detail empty")
    func poweringOn() async throws {
        let recorder = recorder(options: TraceOptions(frames: 100_000))
        recorder.record()
        #expect(recorder.state == .running(.powerOn))
        let job = try #require(recorder.job)
        #expect(job.steps.map(\.state) == [.running, .pending, .pending])
        #expect(job.steps[1].detail == nil)
        #expect(job.progress == nil)
        recorder.stop()
        await recorder.settled()
    }

    @Test("Once the last frame has run, the recording is finishing the files, every frame counted")
    func finishingTheFiles() async throws {
        let lastFrame = Gate()
        let recorder = TraceRecorderViewModel(folder: folder, home: sandbox.root, bios: traceBIOS(), options: TraceOptions(frames: 3)) { _, progress in
            for frame in 1...3 { await progress(frame) }
            await lastFrame.wait()
            return .finished(TraceReport(frames: 3, instructions: 9, cpuCycles: 99, seconds: 0.5))
        }
        recorder.record()
        #expect(await eventually { recorder.state == .running(.finish) })
        let job = try #require(recorder.job)
        #expect(job.steps.map(\.state) == [.done, .done, .running])
        #expect(job.steps[1].detail == "3 of 3" && job.progress == nil)
        await lastFrame.open()
        await recorder.settled()
        #expect(recorder.lastRecording == "3 frames, 9 instructions, 99 CPU cycles, 0.500 s emulating, 0 M instructions/s")
    }

    @Test("Done: every step done, the report as the output, Done; closing keeps it as the last recording")
    func done() async throws {
        let recorder = await recorded(frames: 2)
        guard case .done(let report) = recorder.state else { Issue.record("\(recorder.state)"); return }
        let job = try #require(recorder.job)
        #expect(job.steps.map(\.state) == [.done, .done, .done])
        #expect(job.steps[1] == JobPresentation.Step("Run 2 frames", detail: "2 of 2", state: .done))
        #expect(job.output == report.line && job.summary == nil && job.progress == nil)
        #expect(job.actions == [JobPresentation.Action("Done", role: .finish)])
        #expect(recorder.lastRecording == report.line)
        recorder.finish()
        #expect(recorder.state == .idle && recorder.job == nil)
        #expect(recorder.lastRecording == report.line)
        #expect(recorder.canRecord)
    }

    @Test("A recording's frames are the form's at Record: a field changed meanwhile is the next one's")
    func theFormAtRecord() async throws {
        let recorder = recorder(options: TraceOptions(frames: 100_000))
        recorder.record()
        recorder.setFrames(5)
        #expect(recorder.job?.steps[1].name == "Run 100,000 frames")
        recorder.stop()
        await recorder.settled()
        #expect(recorder.options.frames == 5)
    }

    @Test("Record does nothing while a recording runs")
    func oneAtATime() async {
        let recorder = await running(atLeast: 1)
        let frame = recorder.frame
        recorder.record()
        #expect(recorder.isRunning && recorder.frame >= frame)
        recorder.stop()
        await recorder.settled()
    }

    // MARK: Stop

    @Test("Stop ends the recording where it is and deletes the unfinished files, and the sheet says why")
    func stopDeletesTheFiles() async throws {
        let recorder = await running(atLeast: 2)
        #expect(exists(TraceOptions.instructionTrace(in: folder)) && exists(TraceOptions.frameTrace(in: folder)))
        recorder.stop()
        guard case .stopped(let frame) = recorder.state else { Issue.record("\(recorder.state)"); return }
        #expect(frame >= 2)
        let job = try #require(recorder.job)
        #expect(job.summary == JobPresentation.Summary("Stopped at frame \(Figures.grouped(frame)). A trace can’t be resumed, so iStation deleted the unfinished files.", tone: .warning))
        #expect(job.steps.map(\.state) == [.done, .stopped, .pending])
        #expect(job.actions == [JobPresentation.Action("Close", role: .close), JobPresentation.Action("Record Again", role: .retry)])
        await recorder.settled()
        #expect(!exists(TraceOptions.instructionTrace(in: folder)) && !exists(TraceOptions.frameTrace(in: folder)))
        #expect(recorder.state == .stopped(atFrame: frame))
        #expect(recorder.lastRecording == nil)
    }

    @Test("A Stop that lands after the recording's last check, its files finished, still deletes them and keeps no report")
    func stopAfterTheLastCheck() async throws {
        // The run is past every cancellation check — its files written and finished — when Stop lands;
        // it reports finished all the same (the reviewer's race, 40 in 40).
        let pastTheLastCheck = Gate()
        let folder = self.folder
        let recorder = TraceRecorderViewModel(folder: folder, home: sandbox.root, bios: traceBIOS(), options: TraceOptions(frames: 2)) { _, progress in
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            _ = try? writeTrace([instruction(0xBFC0_0000, 0, cycles: 1)], to: TraceOptions.instructionTrace(in: folder))
            _ = try? writeTrace([], granularity: .frame, to: TraceOptions.frameTrace(in: folder))
            for frame in 1...2 { await progress(frame) }
            await pastTheLastCheck.wait()
            return .finished(TraceReport(frames: 2, instructions: 9, cpuCycles: 99, seconds: 0.5))
        }
        recorder.record()
        #expect(await eventually { recorder.state == .running(.finish) })
        recorder.stop()
        #expect(recorder.state == .stopped(atFrame: 2))
        await pastTheLastCheck.open()
        await recorder.settled()
        #expect(recorder.state == .stopped(atFrame: 2), "the sheet says it stopped")
        #expect(!exists(TraceOptions.instructionTrace(in: folder)) && !exists(TraceOptions.frameTrace(in: folder)), "and so its files are gone")
        #expect(recorder.lastRecording == nil, "a stopped recording is no last recording")
    }

    @Test("Stop before the first frame deletes whatever was begun, and stops at frame 0")
    func stopWhilePoweringOn() async {
        let recorder = recorder(options: TraceOptions(frames: 100_000))
        recorder.record()
        recorder.stop()
        #expect(recorder.state == .stopped(atFrame: 0))
        #expect(recorder.job?.steps.map(\.state) == [.stopped, .pending, .pending])
        await recorder.settled()
        #expect(!exists(TraceOptions.instructionTrace(in: folder)) && !exists(TraceOptions.frameTrace(in: folder)))
    }

    @Test("Record Again after a stop records afresh once the stopped one's files are gone, and keeps the new ones")
    func recordAgain() async throws {
        let recorder = await running(atLeast: 1)
        recorder.stop()
        recorder.setFrames(1)
        recorder.perform(JobPresentation.Action("Record Again", role: .retry))
        await recorder.settled()
        guard case .done(let report) = recorder.state else { Issue.record("\(recorder.state)"); return }
        #expect(report.frames == 1)
        #expect(try records(TraceOptions.frameTrace(in: folder)).count == 1)
        #expect(exists(TraceOptions.instructionTrace(in: folder)))
    }

    @Test("Stop does nothing unless a recording runs")
    func stopOnlyWhileRunning() async {
        let idle = recorder()
        idle.stop()
        #expect(idle.state == .idle)
        let done = await recorded(frames: 1)
        let state = done.state
        done.stop()
        #expect(done.state == state)
    }

    // MARK: Failures

    @Test("A BIOS of the wrong size fails at power-on: the sheet says so, names the call, and offers Record Again")
    func aWrongSizeBIOS() async throws {
        let recorder = recorder(bios: traceBIOS(wrongSizeBIOS))
        recorder.record()
        await recorder.settled()
        #expect(recorder.state == .failed(.powerOn, details: "PS1TracingConsole.powerOn(bios:tracer:) threw PS1Error.biosSize(1000)"))
        let job = try #require(recorder.job)
        #expect(job.steps.map(\.state) == [.failed, .pending, .pending])
        #expect(job.summary == JobPresentation.Summary("The trace couldn’t be recorded.", tone: .danger))
        #expect(job.output == "PS1TracingConsole.powerOn(bios:tracer:) threw PS1Error.biosSize(1000)")
        #expect(job.actions == [JobPresentation.Action("Close", role: .close), JobPresentation.Action("Record Again", role: .retry)])
        #expect(!exists(TraceOptions.instructionTrace(in: folder)))
    }

    @Test("A BIOS that can't be read fails at power-on, naming the read")
    func anUnreadableBIOS() async {
        let recorder = recorder(bios: unreadableBIOS())
        recorder.record()
        await recorder.settled()
        #expect(recorder.state == .failed(.powerOn, details: "TraceBIOS.read() threw TestError.unreadable"))
    }

    // MARK: Closing the sheet

    @Test("Close closes a stopped or failed sheet; it does nothing while recording or once done")
    func close() async {
        let failed = recorder(bios: traceBIOS(wrongSizeBIOS))
        failed.record()
        await failed.settled()
        failed.perform(JobPresentation.Action("Close", role: .close))
        #expect(failed.state == .idle)

        let done = await recorded(frames: 1)
        done.close()
        #expect(done.isShowingJob)

        let running = await running(atLeast: 1)
        running.close()
        #expect(running.isRunning)
        running.stop()
        running.close()
        #expect(running.state == .idle)
        await running.settled()
    }

    @Test("The sheet closed without a button stops a recording, closes a done one and a failed one")
    func dismiss() async {
        let running = await running(atLeast: 1)
        running.dismiss()
        guard case .stopped = running.state else { Issue.record("\(running.state)"); return }
        running.dismiss()
        #expect(running.state == .idle)
        await running.settled()
        #expect(!exists(TraceOptions.frameTrace(in: folder)))

        let done = await recorded(frames: 1)
        done.dismiss()
        #expect(done.state == .idle && done.lastRecording != nil)
    }

    @Test("Stop and Done from the sheet's buttons")
    func theButtons() async {
        let running = await running(atLeast: 1)
        running.perform(JobPresentation.Action("Stop", role: .stop))
        guard case .stopped = running.state else { Issue.record("\(running.state)"); return }
        await running.settled()

        let done = await recorded(frames: 1)
        done.perform(JobPresentation.Action("Done", role: .finish))
        #expect(done.state == .idle)
    }

    @Test("Record's tooltip names the design's ⇧⌘R")
    func recordsTooltip() {
        #expect(ToolsText.recordHelp == Shortcut.recordTrace.help("Record"))
    }
}
#endif
