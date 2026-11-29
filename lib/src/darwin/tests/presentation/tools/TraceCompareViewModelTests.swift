// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import DataTracing
import Foundation
import os
import PresentationStyles
@testable import PresentationTools
import SupportSandbox
import Testing

/// The Compare tab: two traces chosen, `TraceDiff.firstDivergence` run over them, and its result in the
/// words `istation-run diff` prints, records quoted as TraceKit's types describe themselves (decided
/// 2026-11-22) — over small traces written in a `Sandbox`.
@MainActor
@Suite("Trace compare") struct TraceCompareViewModelTests {
    let sandbox: Sandbox

    init() throws {
        sandbox = try Sandbox()
    }

    /// Four instruction records from the reset vector.
    let four: [TraceRecord] = (0..<4).map { instruction(0xBFC0_0000 + 4 * UInt32($0), 0x2400_0000 + UInt32($0), cycles: UInt64(4 * $0 + 4)) }

    /// Compares `left` with `right`, written as traces, through the view-model's intents.
    func compared(_ left: [TraceRecord], _ right: [TraceRecord], granularity rightGranularity: TraceGranularity = .instruction) async throws -> TraceComparison {
        let compare = TraceCompareViewModel()
        compare.choose(.left)
        compare.pick(try writeTrace(left, to: sandbox.url("left.trace")))
        compare.choose(.right)
        compare.pick(try writeTrace(right, granularity: rightGranularity, to: sandbox.url("right.trace")))
        compare.compare()
        await compare.settled()
        return try #require(compare.result)
    }

    // MARK: istation-run diff's words

    @Test("A trace and its copy are identical, in istation-run's words")
    func aTraceAndItsCopy() async throws {
        let result = try await compared(four, four)
        #expect(result.text == "identical: 4 records")
        #expect(result.verdict == .identical)
        #expect(result.headline == "They’re identical" && result.tone == .ok)
    }

    @Test("A recorded trace and a copy of its file are identical")
    func aFileAndItsCopy() async throws {
        let original = try writeTrace(four + [.fullState(FullStateRecord(cycles: 16, pc: 0xBFC0_000C, gpr: Array(repeating: 7, count: 32), hi: 1, lo: 2, sr: 3, cause: 4, epc: 5))], to: sandbox.url("cpu.trace"))
        let copy = sandbox.url("Copy/cpu.trace")
        try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: original, to: copy)
        let compare = TraceCompareViewModel(left: original, right: copy)
        compare.compare()
        await compare.settled()
        #expect(compare.result?.text == "identical: 5 records")
    }

    @Test("Two traces differing at a later record name it, its fields, and both records as TraceKit describes them")
    func aLaterDivergence() async throws {
        var right = four
        right[2] = instruction(0xBFC0_0008, 0, cycles: 12)
        let result = try await compared(four, right)
        #expect(result.verdict == .diverged(atRecord: 2))
        #expect(result.text == """
            first divergence at record 2 of 4 and 4: word
              left:  \(four[2])
              right: \(right[2])
            """)
        #expect(result.text.contains("left:  instruction(DataTracing.InstructionRecord(pc: 3217031176, word: 603979778, cycles: 12, registerChecksum: 7))"))
        #expect(result.headline == "They differ at record 2" && result.tone == .warning)
    }

    @Test("The design's own divergence: two images' first records, in the very words html/main.html records")
    func theDesignsDivergence() async throws {
        let left = [TraceRecord.instruction(InstructionRecord(pc: 3_217_031_168, word: 1_082_155_008, cycles: 20, registerChecksum: 7_196_740_607_524_074_293))] + Array(four.prefix(2))
        let right = [TraceRecord.instruction(InstructionRecord(pc: 3_217_031_168, word: 0, cycles: 20, registerChecksum: 7_196_740_607_524_074_293))] + Array(four.prefix(1))
        let result = try await compared(left, right)
        #expect(result.text == "first divergence at record 0 of 3 and 2: word\n  left:  instruction(DataTracing.InstructionRecord(pc: 3217031168, word: 1082155008, cycles: 20, registerChecksum: 7196740607524074293))\n  right: instruction(DataTracing.InstructionRecord(pc: 3217031168, word: 0, cycles: 20, registerChecksum: 7196740607524074293))")
        #expect(result.headline == "They differ at the first record" && result.tone == .warning)
        let design = try String(contentsOf: ToolsTextTests.prototype, encoding: .utf8)
        let shape = result.text.replacingOccurrences(of: "of 3 and 2", with: "of 56689 and 56625").replacingOccurrences(of: "\n", with: "\\n")
        #expect(design.contains(shape), "html/main.html records the divergence as istation-run prints it")
    }

    @Test("Every differing field is named, in TraceDiff's order")
    func everyDifferingField() async throws {
        var right = four
        right[1] = instruction(0xBFC0_1000, 0, cycles: 9, checksum: 8)
        let result = try await compared(four, right)
        #expect(result.text.hasPrefix("first divergence at record 1 of 4 and 4: pc, word, cycles, registerChecksum\n"))
    }

    @Test("A full state's differing registers are named by number")
    func aFullStatesRegisters() async throws {
        func state(_ gpr4: UInt32) -> TraceRecord {
            var gpr = [UInt32](repeating: 0, count: 32)
            gpr[4] = gpr4
            return .fullState(FullStateRecord(cycles: 20, pc: 0xBFC0_0010, gpr: gpr, hi: 0, lo: 0, sr: 0, cause: 0, epc: 0))
        }
        let result = try await compared(four + [state(1)], four + [state(2)])
        #expect(result.text.hasPrefix("first divergence at record 4 of 5 and 5: gpr[4]\n"))
    }

    @Test("One trace ending first agrees to the shorter's end, as istation-run says it, the ended side a dash")
    func theShortersEnd() async throws {
        let result = try await compared(Array(four.prefix(3)), four)
        #expect(result.verdict == .agreedToTheShortersEnd)
        #expect(result.text == "agree to the shorter's end at record 3 of 3 and 4: end of trace\n  left:  —\n  right: \(four[3])")
        #expect(result.headline == "They agree until the shorter one ends" && result.tone == .ok)
    }

    @Test("An empty trace beside another agrees to its end at record 0")
    func anEmptyTrace() async throws {
        let result = try await compared([], four)
        #expect(result.text.hasPrefix("agree to the shorter's end at record 0 of 0 and 4: end of trace"))
    }

    @Test("Traces of different granularities can't be compared: the call and what it threw")
    func differentGranularities() async throws {
        let result = try await compared(four, [.frame(FrameRecord(frame: 0, ramChecksum: 1, imageChecksum: 0, audioChecksum: 0))], granularity: .frame)
        #expect(result.verdict == .failed)
        #expect(result.text == "TraceDiff.firstDivergence(_:_:ignoringCycles:) threw TraceError.granularityMismatch")
        #expect(result.headline == "They couldn’t be compared" && result.tone == .danger)
    }

    @Test("A file that isn't a trace can't be compared: the reader's refusal")
    func notATrace() async throws {
        let compare = TraceCompareViewModel(left: try sandbox.write("not a trace", to: "notes.txt"), right: try writeTrace(four, to: sandbox.url("right.trace")))
        compare.compare()
        await compare.settled()
        #expect(compare.result?.text == "TraceReader(url:) threw TraceError.notATrace")
        #expect(compare.result?.verdict == .failed)
    }

    @Test("A trace cut short mid-record can't be compared: where it was cut")
    func aTruncatedTrace() async throws {
        let whole = try Data(contentsOf: writeTrace(four, to: sandbox.url("whole.trace")))
        let cut = try sandbox.write(whole.prefix(whole.count - 3), to: "cut.trace")
        let compare = TraceCompareViewModel(left: cut, right: sandbox.url("whole.trace"))
        compare.compare()
        await compare.settled()
        #expect(compare.result?.text == "TraceReader.next() threw TraceError.truncated(offset: 91)")
    }

    // MARK: Choosing and comparing

    @Test("Nothing is chosen at first: each button says Choose…, and Compare is off")
    func nothingChosen() {
        let compare = TraceCompareViewModel()
        #expect(compare.left == nil && compare.right == nil && compare.choosing == nil)
        #expect(compare.name(of: .left) == "Choose…" && compare.name(of: .right) == "Choose…")
        #expect(!compare.canCompare && compare.result == nil && compare.state == .idle)
        compare.compare()
        #expect(compare.state == .idle)
    }

    @Test("Choosing a side opens the chooser for it; the file chosen is that side's, named on its button")
    func choosing() throws {
        let compare = TraceCompareViewModel()
        compare.choose(.right)
        #expect(compare.choosing == .right)
        compare.pick(sandbox.url("zero-image.trace"))
        #expect(compare.right == sandbox.url("zero-image.trace") && compare.left == nil && compare.choosing == nil)
        #expect(compare.name(of: .right) == "zero-image.trace")
        compare.choose(.left)
        compare.cancelChoosing()
        #expect(compare.choosing == nil && compare.left == nil)
    }

    @Test("A file the chooser hands over after it has closed is still the side it was opened for")
    func aFileAfterTheChooserCloses() {
        let compare = TraceCompareViewModel()
        compare.choose(.left)
        compare.cancelChoosing()
        compare.pick(sandbox.url("cpu-check.trace"))
        #expect(compare.left == sandbox.url("cpu-check.trace") && compare.right == nil)
        let fresh = TraceCompareViewModel()
        fresh.pick(sandbox.url("stray.trace"))
        #expect(fresh.left == nil && fresh.right == nil, "a file with no chooser ever opened is no side's")
    }

    @Test("A new choice clears the last result, and Compare is on once both are chosen")
    func aNewChoiceClearsTheResult() async throws {
        let left = try writeTrace(four, to: sandbox.url("cpu-check.trace"))
        let compare = TraceCompareViewModel(left: left, right: left)
        #expect(compare.canCompare)
        compare.compare()
        await compare.settled()
        #expect(compare.result != nil)
        compare.choose(.right)
        compare.pick(try writeTrace(Array(four.prefix(1)), to: sandbox.url("zero-image.trace")))
        #expect(compare.result == nil && compare.state == .idle)
    }

    @Test("A comparison under way shows comparing, turns Compare off, and ignores a second press")
    func comparing() async throws {
        let big = (0..<200_000).map { instruction(0xBFC0_0000, UInt32($0), cycles: UInt64($0)) }
        let left = try writeTrace(big, to: sandbox.url("left.trace"))
        let compare = TraceCompareViewModel(left: left, right: left)
        compare.compare()
        #expect(compare.state == .comparing && !compare.canCompare)
        compare.compare()
        await compare.settled()
        #expect(compare.result?.text == "identical: 200000 records")
    }

    @Test("A comparison whose task is cancelled stops reading and finds nothing")
    func aCancelledComparison() async throws {
        let big = (0..<200_000).map { instruction(0xBFC0_0000, UInt32($0), cycles: UInt64($0)) }
        let left = try writeTrace(big, to: sandbox.url("left.trace"))
        let found = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await TraceComparison.compare(left, left)
        }.value
        #expect(found == nil)
        #expect(await TraceComparison.compare(left, left)?.text == "identical: 200000 records")
    }

    @Test("A comparison cancelled while it counts either trace stops at the count's next look and finds nothing")
    func cancelledWhileCounting() async throws {
        let interval = TraceDiff.cancellationInterval
        let records = (0..<2 * interval + 10).map { instruction(0xBFC0_0000, UInt32($0), cycles: UInt64($0)) }
        let left = try writeTrace(records, to: sandbox.url("left.trace"))
        let right = try writeTrace(records, to: sandbox.url("right.trace"))
        // Cancelled just past the left count's first look, past its second, and past the right count's first.
        for (trace, cancelledAt) in [(left, 1), (left, interval + 1), (right, 1)] {
            let counted = OSAllocatedUnfairLock(initialState: [URL: Int]())
            let found = await Task {
                await TraceComparison.compare(left, right) { url, record in
                    counted.withLock { $0[url] = record + 1 }
                    if url == trace && record == cancelledAt { withUnsafeCurrentTask { $0?.cancel() } }
                }
            }.value
            let side = trace == left ? "left" : "right"
            #expect(found == nil, "cancelled after the \(side) count's record \(cancelledAt)")
            let nextLook = (cancelledAt / interval + 1) * interval
            #expect(counted.withLock { $0[trace] } == nextLook, "cancelled after the \(side) count's record \(cancelledAt), it counts to record \(nextLook), its next look, of \(records.count)")
            if trace == left {
                #expect(counted.withLock { $0[right] } == nil, "the right trace is never counted")
            } else {
                #expect(counted.withLock { $0[left] } == records.count, "the left trace was counted whole first")
            }
        }
    }

    @Test("A comparison cancelled once both traces are counted finds nothing, never going on to compare them")
    func cancelledOnceCounted() async throws {
        // Two traces TraceDiff refuses to compare: had the comparison gone on, it would have failed.
        let left = try writeTrace(four, to: sandbox.url("left.trace"))
        let frames = (0..<3).map { TraceRecord.frame(FrameRecord(frame: UInt64($0), ramChecksum: 1, imageChecksum: 0, audioChecksum: 0)) }
        let right = try writeTrace(frames, granularity: .frame, to: sandbox.url("right.trace"))
        #expect(await TraceComparison.compare(left, right)?.verdict == .failed)
        let found = await Task {
            await TraceComparison.compare(left, right) { url, record in
                // The right trace's last record: its count then ends without another look.
                if url == right && record == frames.count - 1 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }.value
        #expect(found == nil, "cancelled as the count ends, it finds nothing — not the failure comparing would give")
    }

    @Test("A choice made while comparing cancels it, and Compare stays off until it has ended")
    func aChoiceWhileComparingWaitsForTheWorkToEnd() async throws {
        let held = Gate()
        let seen = Cancellation()
        let compare = TraceCompareViewModel(left: sandbox.url("a.trace"), right: sandbox.url("b.trace")) { _, _ in
            await held.wait()
            await seen.note(Task.isCancelled)
            return PreviewTools.identical
        }
        compare.compare()
        compare.choose(.left)
        compare.pick(sandbox.url("c.trace"))
        #expect(compare.state == .idle)
        #expect(!compare.canCompare, "the cancelled comparison is still reading")
        compare.compare()
        #expect(compare.state == .idle, "a press meanwhile does nothing")
        await held.open()
        await compare.settled()
        #expect(await seen.wasCancelled == true)
        #expect(compare.result == nil && compare.canCompare)
    }

    @Test("A choice made while comparing drops that comparison's result")
    func aChoiceWhileComparing() async throws {
        let big = (0..<200_000).map { instruction(0xBFC0_0000, UInt32($0), cycles: UInt64($0)) }
        let left = try writeTrace(big, to: sandbox.url("left.trace"))
        let compare = TraceCompareViewModel(left: left, right: left)
        compare.compare()
        compare.choose(.left)
        compare.pick(try writeTrace(four, to: sandbox.url("other.trace")))
        await compare.settled()
        #expect(compare.result == nil && compare.state == .idle)
    }
}

/// Whether a scripted comparison saw its task cancelled.
actor Cancellation {
    private(set) var wasCancelled: Bool?

    func note(_ cancelled: Bool) {
        wasCancelled = cancelled
    }
}
#endif
