// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import Foundation
import Observation

/// The Tools pane's Compare tab, as the design's `Mac-ToolsCompare` draws it: a left and a right trace,
/// each chosen through the system's file chooser — `choosing`, which the view binds `.fileImporter` to,
/// the file it gives coming back through `pick(_:)` — then Compare, which runs `TraceDiff.firstDivergence`
/// off the main actor and shows its answer in `istation-run diff`'s words (`TraceComparison`). A new
/// choice clears the last answer. Personal builds only (ADR 0026).
@MainActor
@Observable
public final class TraceCompareViewModel {
    /// One of the two traces.
    public enum Side: Sendable, Equatable {
        case left, right
    }

    /// Where the comparison stands.
    public enum State: Sendable, Equatable {
        /// Nothing compared since the traces were chosen.
        case idle
        /// Comparing them now.
        case comparing
        /// Compared, with what was found.
        case compared(TraceComparison)
    }

    /// The left trace; nil until chosen.
    public private(set) var left: URL?
    /// The right trace; nil until chosen.
    public private(set) var right: URL?
    /// The side the system's file chooser is open for; nil while it's closed. The view binds
    /// `.fileImporter` to it and hands the file chosen to `pick(_:)`, or closes it with `cancelChoosing()`.
    public private(set) var choosing: Side?
    /// The side the chooser was last opened for: the file it hands over is that side's, even when it
    /// arrives after the chooser has closed, as the system may close it first.
    @ObservationIgnored private var chosenSide: Side?
    /// Compares two traces — `TraceComparison`'s own, or a preview's, which reads no file — nil once its
    /// task was cancelled.
    @ObservationIgnored private let comparing: @Sendable (URL, URL) async -> TraceComparison?
    /// Where the comparison stands.
    public private(set) var state: State = .idle
    /// Whether a comparison is still reading: the current one, or one a new choice cancelled that hasn't
    /// stopped yet. Compare waits for it, so two never read at once.
    public private(set) var isWorking = false

    /// Which comparison is current: a new choice moves it on, and a comparison whose number has passed
    /// shows nothing.
    @ObservationIgnored private var generation = 0
    /// The comparison running, or the last one.
    @ObservationIgnored private var work: Task<Void, Never>?

    /// A comparison of `left` and `right`, either chosen already or not.
    public convenience init(left: URL? = nil, right: URL? = nil) {
        self.init(left: left, right: right) { await TraceComparison.compare($0, $1) }
    }

    /// A comparison whose traces `comparing` compares: the previews' way to show a finding without a file.
    init(left: URL?, right: URL?, comparing: @escaping @Sendable (URL, URL) async -> TraceComparison?) {
        self.left = left
        self.right = right
        self.comparing = comparing
    }

    deinit {
        work?.cancel()
    }

    // MARK: - Intents

    /// Opens the file chooser for `side`'s trace: its button.
    public func choose(_ side: Side) {
        choosing = side
        chosenSide = side
    }

    /// The file the chooser gave: the trace of the side it was opened for, the last answer cleared.
    /// Nothing before a chooser has opened.
    public func pick(_ url: URL) {
        guard let side = chosenSide else { return }
        choosing = nil
        switch side {
        case .left: left = url
        case .right: right = url
        }
        generation += 1
        work?.cancel()
        state = .idle
    }

    /// Closes the chooser with nothing chosen.
    public func cancelChoosing() {
        choosing = nil
    }

    /// Compares the two traces: Compare. Nothing unless both are chosen and no comparison is reading, a
    /// cancelled one included.
    public func compare() {
        guard canCompare, let left, let right else { return }
        generation += 1
        let run = generation
        state = .comparing
        isWorking = true
        let comparing = self.comparing
        work = Task { [weak self] in
            let comparison = await comparing(left, right)
            // Only one comparison reads at a time, so the one ending is the last begun.
            guard let self else { return }
            self.isWorking = false
            guard run == self.generation, let comparison else { return }
            self.state = .compared(comparison)
        }
    }

    // MARK: - What the tab shows

    /// Whether Compare compares now: both traces chosen, and no comparison reading.
    public var canCompare: Bool {
        left != nil && right != nil && !isWorking
    }

    /// What the last comparison found; nil until one has run since the traces were chosen.
    public var result: TraceComparison? {
        if case .compared(let comparison) = state { return comparison }
        return nil
    }

    /// The title of `side`'s button: its trace's file name, or Choose… before one is chosen.
    public func name(of side: Side) -> String {
        (side == .left ? left : right)?.lastPathComponent ?? ToolsText.choose
    }

    /// The chooser's message for the side it is open for: the design's picker title.
    public var chooserMessage: String {
        choosing == .right ? ToolsText.chooseRight : ToolsText.chooseLeft
    }

    /// Waits until the comparison running has ended; the tests' way to know.
    func settled() async {
        await work?.value
    }
}
#endif
