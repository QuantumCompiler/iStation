// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessSession
import CoreGraphics
import Observation
import PresentationStyles

/// The Tools pane's VRAM tab, as the design's `Mac-ToolsVram` draws it: the console's whole VRAM, 1024 × 512
/// at 16 bits, read from the player's session on demand (`ConsoleSessionControls.vramSnapshot()`, 1 MB, so
/// never streamed), converted as 15-bit colour by `styles`' one converter (`RGBAConversion`) and made an
/// image off the main actor, and shown at three quarters of its size.
///
/// The app has it read each time a run pauses (`follow()`) — Stop and Reset ask first, pausing — since
/// the pane shows only while no run plays and the session releases its console, VRAM and all, once
/// stopped; and the tab reads it as it shows and once a second after (`watch()`), as no frame is drawn
/// while it shows. What it last read is kept while the session has none to give, and let go as a new run
/// starts, so an earlier run's VRAM never shows as this one's. Personal builds only (ADR 0026).
@MainActor
@Observable
public final class VRAMViewModel {
    /// VRAM's width in pixels.
    nonisolated public static let width = 1024
    /// VRAM's height in pixels.
    nonisolated public static let height = 512
    /// The size the tab shows VRAM at: three quarters of its own, 768 × 384, as the design draws it.
    public static let shownSize = CGSize(width: CGFloat(width) * 3 / 4, height: CGFloat(height) * 3 / 4)
    /// How often the tab reads VRAM while it shows: once a second. The pane shows only while no run plays,
    /// so no frame changes VRAM under it; reading 60 times a second would copy 1 MB each time for nothing.
    /// The second's read only notices the console released since.
    public static let refreshInterval: Duration = .seconds(1)

    /// VRAM as last read, ready to draw; nil until the session has had a console to read.
    public private(set) var image: CGImage?
    /// Whether `image` is kept from before: the session had no VRAM to give at the last read, the console
    /// stopped and released since.
    public private(set) var isHeld = false

    /// VRAM as last read, as RGBA, 4 bytes a pixel: what `image` draws.
    @ObservationIgnored private(set) var rgba: [UInt8]?
    /// The halfwords last read, so a VRAM that hasn't changed isn't converted again.
    @ObservationIgnored private var halfwords: [UInt16]?
    /// Whether a read is under way: the tab's and a pause's never overlap.
    @ObservationIgnored private var isReading = false
    /// How many times what was read has been let go for a new run: a read begun before is dropped.
    @ObservationIgnored private var cleared = 0

    private let session: any ConsoleSessionControls

    /// The VRAM tab over `session`, the player's.
    public init(session: any ConsoleSessionControls) {
        self.session = session
    }

    /// Reads VRAM now and shows it: converted and made an image off the main actor unless unchanged, or,
    /// while the session has no console, what was read before, held. A read already under way stands for
    /// this one; one a new run began during is dropped.
    public func refresh() async {
        guard !isReading else { return }
        isReading = true
        defer { isReading = false }
        let run = cleared
        let read = await session.vramSnapshot()
        guard run == cleared else { return }
        guard let read, read.count == Self.width * Self.height else {
            if image != nil, !isHeld { isHeld = true }
            return
        }
        let previous = halfwords
        let shown = await Task.detached(priority: .utility) { () -> (rgba: [UInt8], image: CGImage?)? in
            guard let converted = Self.converted(read, unless: previous) else { return nil }
            return (converted, RGBAConversion.image(converted, width: Self.width, height: Self.height))
        }.value
        guard run == cleared else { return }
        halfwords = read
        if isHeld { isHeld = false }
        if let shown {
            rgba = shown.rgba
            image = shown.image
        }
    }

    /// Lets go of what was read, as a new run starts: its VRAM isn't this run's.
    func clear() {
        cleared += 1
        image = nil
        rgba = nil
        halfwords = nil
        if isHeld { isHeld = false }
    }

    /// `halfwords`, VRAM's rows, as RGBA through the shared converter, read as 15-bit colour; nil when they
    /// are `previous`, unchanged. Off the main actor.
    nonisolated private static func converted(_ halfwords: [UInt16], unless previous: [UInt16]?) -> [UInt8]? {
        guard halfwords != previous else { return nil }
        // Little-endian halfwords, as VRAM's raw rows are: their bytes are those rows.
        return halfwords.withUnsafeBytes { rows in
            RGBAConversion.rgba(rows, width: width, height: height, bytesPerRow: width * 2, depth: .fifteenBit)
        }
    }

    /// Reads VRAM every `interval` until the task running it is cancelled: the tab's view runs it while it
    /// shows.
    public func watch(every interval: Duration = refreshInterval) async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: interval)
        }
    }

    /// Follows the session's snapshots until the task running it is cancelled, letting go of what was read
    /// as a run starts and reading VRAM each time one pauses — the app runs it while the player shows —
    /// across a stop too, as the Tools pane follows.
    public func follow() async {
        var state: ConsoleSessionSnapshot.State?
        while !Task.isCancelled {
            for await snapshot in await session.snapshots() {
                guard !Task.isCancelled else { return }
                if snapshot.state == .running, state != .running, state != .paused { clear() }
                if snapshot.state == .paused, state != .paused { await refresh() }
                state = snapshot.state
            }
            guard state == .stopped else { return }
        }
    }

    /// The line under VRAM: what it shows, and, while what shows is held, that the console has stopped since.
    public var caption: String {
        isHeld ? ToolsText.vramCaption + " " + ToolsText.vramHeld : ToolsText.vramCaption
    }
}
#endif
