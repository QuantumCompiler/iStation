// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Observation

/// The acknowledgements screen: every notice the app carries (ADR 0014).
///
/// Its entries come only from the acknowledgements list, `lib/src/darwin/apps/Acknowledgements.json`,
/// through `Acknowledgement.bundled(for:)`: the screen shows what the list says, nothing typed by hand.
@MainActor
@Observable
public final class AcknowledgementsViewModel {
    /// Each visibly different state of the screen.
    public enum State: Equatable, Sendable {
        /// The app carries no third-party code.
        case empty
        /// The app carries these notices.
        case listed
    }

    /// The notices, in the list's order.
    public private(set) var entries: [Acknowledgement]

    /// The entries whose notice shows in full, by name. Each starts closed, under its copyright line:
    /// every notice is on the screen, a disclosure away (ADR 0014 §4).
    public private(set) var openNotices: Set<Acknowledgement.ID> = []

    /// The screen listing `entries`.
    public init(entries: [Acknowledgement] = []) {
        self.entries = entries
    }

    /// Which state the screen is in.
    public var state: State { entries.isEmpty ? .empty : .listed }

    /// Whether `entry`'s notice shows in full.
    public func showsNotice(of entry: Acknowledgement) -> Bool {
        openNotices.contains(entry.id)
    }

    /// Opens `entry`'s full notice, or closes it with `shows` false. An entry the screen doesn't list
    /// has no notice to open.
    public func showNotice(of entry: Acknowledgement, _ shows: Bool = true) {
        guard entries.contains(entry) else { return }
        if shows { openNotices.insert(entry.id) } else { openNotices.remove(entry.id) }
    }

    /// What the screen says when there is nothing to list.
    public var emptyMessage: String { "iStation includes no third-party code yet." }
}
