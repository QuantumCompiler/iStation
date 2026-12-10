// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import DataTracing
import Foundation
import PresentationStyles

/// Two traces compared, as the Compare tab shows it: `TraceDiff.firstDivergence`'s answer in the words
/// `istation-run diff` prints — "identical: 60 records", "first divergence at record 0 of 56689 and
/// 56625: word" with both records as TraceKit's types describe themselves, or "agree to the shorter's
/// end…" — and a headline in its tone over it (decided 2026-11-22). Personal builds only (ADR 0026).
public struct TraceComparison: Sendable, Equatable {
    /// What the comparison found.
    public enum Verdict: Sendable, Equatable {
        /// Every record agrees, and both traces end together.
        case identical
        /// The traces first differ at this record, counting from 0.
        case diverged(atRecord: Int)
        /// Every record agrees until the shorter trace ends: `istation-run diff` passes it.
        case agreedToTheShortersEnd
        /// A trace couldn't be read, or the two record different things.
        case failed
    }

    /// What it found.
    public let verdict: Verdict
    /// What `istation-run diff` prints for the same two traces, or the call that threw and what it threw.
    public let text: String

    /// A comparison's finding, in its words.
    public init(verdict: Verdict, text: String) {
        self.verdict = verdict
        self.text = text
    }

    /// The line over the text.
    public var headline: String {
        switch verdict {
        case .identical: ToolsText.identical
        case .diverged(let record): record == 0 ? ToolsText.differAtFirst : ToolsText.differ(atRecord: record)
        case .agreedToTheShortersEnd: ToolsText.agreeToTheShortersEnd
        case .failed: ToolsText.couldntCompare
        }
    }

    /// The tone it's drawn in: a divergence warns, as the design draws it; agreeing is ok, a failure danger.
    public var tone: Tone {
        switch verdict {
        case .identical, .agreedToTheShortersEnd: .ok
        case .diverged: .warning
        case .failed: .danger
        }
    }

    /// Compares the traces at `left` and `right` off the main actor as `istation-run diff` does, with no
    /// options: both streamed and counted, then streamed again to their first divergence, every field
    /// compared, cycles included. Its task cancelled — a new trace chosen meanwhile — it stops reading,
    /// checked as it counts, between the counts and the comparison, and as `TraceDiff` compares, and
    /// finds nothing: nil.
    @concurrent
    static func compare(_ left: URL, _ right: URL) async -> TraceComparison? {
        await compare(left, right, counting: nil)
    }

    /// `compare(_:_:)`, telling `counting` of each record the count reads — its trace, and its place there —
    /// as it reads it: the tests' way to cancel a comparison while it counts.
    @concurrent
    static func compare(_ left: URL, _ right: URL, counting: (@Sendable (URL, Int) -> Void)?) async -> TraceComparison? {
        let counts: (left: Int, right: Int)
        do {
            counts = (try count(left, counting), try count(right, counting))
        } catch is CancellationError {
            return nil
        } catch let failure as Failure {
            return TraceComparison(verdict: .failed, text: Details.threw(failure.call, failure.error))
        } catch {
            return TraceComparison(verdict: .failed, text: Details.threw("TraceReader(url:)", error))
        }
        guard !Task.isCancelled else { return nil }
        let divergence: TraceDivergence?
        do {
            divergence = try TraceDiff.firstDivergence(left, right)
        } catch is CancellationError {
            return nil
        } catch {
            return TraceComparison(verdict: .failed, text: Details.threw("TraceDiff.firstDivergence(_:_:ignoringCycles:)", error))
        }
        guard let divergence else {
            return TraceComparison(verdict: .identical, text: "identical: \(counts.left) records")
        }
        let atTheEnd = divergence.index == min(counts.left, counts.right) && counts.left != counts.right
        let lines = [
            "\(atTheEnd ? "agree to the shorter's end" : "first divergence") at record \(divergence.index) of \(counts.left) and \(counts.right): \(divergence.fields.joined(separator: ", "))",
            "  left:  \(divergence.left.map { "\($0)" } ?? "—")",
            "  right: \(divergence.right.map { "\($0)" } ?? "—")",
        ]
        return TraceComparison(verdict: atTheEnd ? .agreedToTheShortersEnd : .diverged(atRecord: divergence.index), text: lines.joined(separator: "\n"))
    }

    /// A call that threw while counting, and what it threw.
    private struct Failure: Error {
        let call: String
        let error: any Error
    }

    /// The records in the trace at `url`, streamed, as a long trace runs to gigabytes, each told to
    /// `counting`; `CancellationError` once its task is cancelled, looked at as often as `TraceDiff` looks.
    private static func count(_ url: URL, _ counting: (@Sendable (URL, Int) -> Void)?) throws -> Int {
        let reader: TraceReader
        do {
            reader = try TraceReader(url: url)
        } catch {
            throw Failure(call: "TraceReader(url:)", error: error)
        }
        var count = 0
        while true {
            if count % TraceDiff.cancellationInterval == 0 { try Task.checkCancellation() }
            let record: TraceRecord?
            do {
                record = try reader.next()
            } catch {
                throw Failure(call: "TraceReader.next()", error: error)
            }
            guard record != nil else { return count }
            counting?(url, count)
            count += 1
        }
    }
}
#endif
