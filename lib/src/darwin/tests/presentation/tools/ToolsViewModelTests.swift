// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessSession
import Foundation
@testable import PresentationTools
import SupportSandbox
import Testing

/// The Tools pane: its tabs, and the Console and TTY tabs' values from the player's session — its debug
/// snapshot between frames, refreshed each frame while it runs and once paused (decided 2026-11-22) —
/// over a session the tests script.
@MainActor
@Suite("Tools") struct ToolsViewModelTests {
    let sandbox: Sandbox

    init() throws {
        sandbox = try Sandbox()
    }

    /// A pane over `session`, its recorder writing into the sandbox.
    func tools(_ session: FakeSession = FakeSession(), bios: TraceBIOS? = traceBIOS()) -> ToolsViewModel {
        ToolsViewModel(session: session, recorder: TraceRecorderViewModel(folder: sandbox.url("Traces"), home: sandbox.root, bios: bios))
    }

    /// `tools` following its session on a task of its own, as the pane's view does while it shows.
    func following(_ tools: ToolsViewModel) -> Task<Void, Never> {
        Task { await tools.follow() }
    }

    // MARK: Tabs

    @Test("The tabs are Console, TTY, Trace, Compare and VRAM, in the design's order, Console first")
    func theTabs() {
        let tools = tools()
        #expect(ToolsViewModel.Tab.allCases == [.console, .tty, .trace, .compare, .vram])
        #expect(ToolsViewModel.Tab.allCases.map(\.name) == ["Console", "TTY", "Trace", "Compare", "VRAM"])
        #expect(tools.tab == .console)
        tools.show(.compare)
        #expect(tools.tab == .compare)
    }

    @Test("Record a Trace… shows the Trace tab and records, when it can")
    func recordATrace() async {
        let tools = tools()
        tools.recordTrace()
        #expect(tools.tab == .trace)
        #expect(tools.recorder.isRunning)
        tools.recorder.stop()
        await tools.recorder.settled()
    }

    @Test("Record a Trace… with Record off only shows the Trace tab")
    func recordATraceWithRecordOff() {
        let tools = tools(bios: nil)
        tools.recordTrace()
        #expect(tools.tab == .trace && tools.recorder.state == .idle)
    }

    // MARK: Console

    @Test("Before anything runs, the Console tab says so and shows no values, and the TTY nothing printed")
    func beforeAnythingRuns() {
        let tools = tools()
        #expect(tools.consoleNote == "Nothing has run yet.")
        #expect(tools.special.isEmpty && tools.registers.isEmpty)
        #expect(tools.ttyText == "Nothing printed yet." && !tools.hasPrinted)
    }

    @Test("Paused, the Console tab shows the snapshot's values as the design writes them")
    func pausedValues() async {
        let session = FakeSession(sessionSnapshot(.paused, frame: 1, instructions: 1_000))
        let tools = tools(session)
        let follow = following(tools)
        #expect(await eventually { !tools.special.isEmpty })
        #expect(tools.consoleNote == "Paused at cycle 19,753.")
        #expect(tools.special == [
            ConsoleValue("pc", "0xBFC00248"), ConsoleValue("epc", "0xBFC00238"), ConsoleValue("hi", "0x00001234"),
            ConsoleValue("lo", "0x56789ABC"), ConsoleValue("sr", "0x00000000"), ConsoleValue("cause", "0x00000024"),
            ConsoleValue("cycles", "19,753"), ConsoleValue("speed", "—"),
        ])
        #expect(tools.registers.count == 32)
        #expect(tools.registers.map(\.name).prefix(4) == ["r0 zero", "r1 at", "r2 v0", "r3 v1"])
        #expect(tools.registers.map(\.name).suffix(4) == ["r28 gp", "r29 sp", "r30 fp", "r31 ra"])
        #expect(tools.registers[2] == ConsoleValue("r2 v0", "0x00004F0B"))
        #expect(tools.registers[0].isZero && !tools.registers[2].isZero)
        #expect(tools.registers[31] == ConsoleValue("r31 ra", "0xBFC00228"))
        follow.cancel()
    }

    @Test("Running, the values follow each frame; paused, they hold the last")
    func valuesFollowTheFrames() async {
        let session = FakeSession(sessionSnapshot(.running, frame: 1, instructions: 100, debug: recordedSnapshot(frame: 1, cycles: 1_000)))
        let tools = tools(session)
        let follow = following(tools)
        #expect(await eventually { tools.consoleNote == "Running at cycle 1,000." })
        for frame in 2...4 {
            await session.send(sessionSnapshot(.running, frame: frame, instructions: UInt64(100 * frame), debug: recordedSnapshot(frame: frame, cycles: UInt64(1_000 * frame))))
            #expect(await eventually { tools.special.first { $0.name == "cycles" }?.value == "\(frame),000" })
        }
        await session.pause()
        #expect(await eventually { tools.consoleNote == "Paused at cycle 4,000." })
        follow.cancel()
    }

    @Test("Instructions per second: unknown until the session measures a second, then each frame's instructions at its rate")
    func instructionsPerSecond() async {
        let session = FakeSession(sessionSnapshot(.running, frame: 60, instructions: 1_000_000))
        let tools = tools(session)
        let follow = following(tools)
        #expect(await eventually { tools.speed == "—" && !tools.special.isEmpty })
        await session.send(sessionSnapshot(.running, frame: 61, framesPerSecond: 60, instructions: 1_028_310))
        #expect(await eventually { tools.speed == "1.7 M instructions/s" })
        await session.send(sessionSnapshot(.running, frame: 63, framesPerSecond: 60, instructions: 1_028_310 + 2 * 2_266_667))
        #expect(await eventually { tools.speed == "136 M instructions/s" })
        #expect(tools.special.last == ConsoleValue("speed", "136 M", unit: "instructions/s"), "its figure and unit apart, for the grid")
        #expect(tools.special.last?.text == "136 M instructions/s")
        await session.pause()
        #expect(await eventually { tools.consoleNote.hasPrefix("Paused") })
        #expect(tools.speed == "136 M instructions/s", "paused, it keeps the last second's")
        await session.send(sessionSnapshot(.running, frame: 0, instructions: 0))
        #expect(await eventually { tools.speed == "—" }, "a power-on or reset measures afresh")
        follow.cancel()
    }

    @Test("Speeds are written as istation-run writes them, M a million; below a million, in full")
    func speeds() {
        #expect(ToolsText.speed(nil) == "—")
        #expect(ToolsText.speed(136_000_000) == "136 M instructions/s")
        #expect(ToolsText.speed(9_990_000) == "10 M instructions/s")
        #expect(ToolsText.speed(1_698_600) == "1.7 M instructions/s")
        #expect(ToolsText.speed(50_000) == "50,000 instructions/s")
        #expect(ToolsText.speed(0) == "0 instructions/s")
    }

    @Test("A speed's figure and unit come apart at the space between them, each whole, so a narrow cell breaks there and nowhere else")
    func aSpeedsFigureAndUnit() {
        #expect(ToolsText.speedParts(nil) == ("—", nil))
        #expect(ToolsText.speedParts(136_000_000) == ("136 M", "instructions/s"))
        #expect(ToolsText.speedParts(9_900_000) == ("9.9 M", "instructions/s"))
        #expect(ToolsText.speedParts(50_000) == ("50,000", "instructions/s"))
        for rate in [nil, 0, 50_000, 1_698_600, 9_900_000, 9_990_000, 136_000_000] as [Double?] {
            let parts = ToolsText.speedParts(rate)
            #expect([parts.figure, parts.unit].compactMap(\.self).joined(separator: " ") == ToolsText.speed(rate), "the parts make the line")
            #expect(ConsoleValue("speed", parts.figure, unit: parts.unit).text == ToolsText.speed(rate))
        }
        #expect(ConsoleValue("pc", "0xBFC00248").text == "0xBFC00248" && ConsoleValue("pc", "0xBFC00248").unit == nil)
    }

    @Test("Once stopped, the Console tab keeps the last values, and follows the next power-on")
    func acrossAStop() async {
        let session = FakeSession(sessionSnapshot(.running, frame: 1, instructions: 10))
        let tools = tools(session)
        let follow = following(tools)
        #expect(await eventually { tools.consoleNote.hasPrefix("Running") })
        await session.stop()
        #expect(await eventually { tools.consoleNote == "Stopped at cycle 19,753." })
        #expect(tools.special.count == 8)
        await session.send(sessionSnapshot(.running, frame: 1, instructions: 10, debug: recordedSnapshot(frame: 1, cycles: 5)))
        #expect(await eventually { tools.consoleNote == "Running at cycle 5." })
        #expect(await session.streamsTaken == 2)
        follow.cancel()
    }

    @Test("A stream that ends without a stop ends the follow, leaving the values as they were")
    func aStreamThatEnds() async {
        let session = FakeSession(sessionSnapshot(.paused, frame: 1, instructions: 10))
        let tools = tools(session)
        let follow = following(tools)
        #expect(await eventually { !tools.special.isEmpty })
        await session.finishStreams()
        await follow.value
        #expect(tools.consoleNote == "Paused at cycle 19,753.")
        #expect(await session.streamsTaken == 1)
    }

    @Test("Cancelling the follow, as the pane going away does, ends it")
    func cancellingEndsTheFollow() async {
        let session = FakeSession(sessionSnapshot(.running, frame: 1, instructions: 10))
        let tools = tools(session)
        let follow = following(tools)
        #expect(await eventually { !tools.special.isEmpty })
        follow.cancel()
        await follow.value
        await session.send(sessionSnapshot(.running, frame: 2, instructions: 20, debug: recordedSnapshot(frame: 2, cycles: 7)))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(tools.consoleNote == "Running at cycle 19,753.")
    }

    @Test("A session powered off before its first frame shows nothing yet")
    func poweredOff() async {
        let tools = tools(FakeSession(ConsoleSessionSnapshot()))
        let follow = following(tools)
        try? await Task.sleep(for: .milliseconds(20))
        #expect(tools.consoleNote == "Nothing has run yet." && tools.special.isEmpty)
        follow.cancel()
    }

    // MARK: TTY

    @Test("The TTY shows everything the console printed, the BIOS's putchar included when kept")
    func theTTY() async {
        let session = FakeSession(sessionSnapshot(.running, frame: 1, instructions: 10, debug: recordedSnapshot(tty: "")))
        let tools = tools(session)
        let follow = following(tools)
        #expect(await eventually { !tools.special.isEmpty })
        #expect(tools.ttyText == "Nothing printed yet." && !tools.hasPrinted)
        await session.send(sessionSnapshot(.running, frame: 2, instructions: 20, debug: recordedSnapshot(frame: 2, tty: "Hello from the program\nOK\n")))
        #expect(await eventually { tools.ttyText == "Hello from the program\nOK\n" })
        #expect(tools.hasPrinted)
        follow.cancel()
    }
}
#endif
