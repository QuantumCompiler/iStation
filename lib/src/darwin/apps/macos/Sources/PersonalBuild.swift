// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessPS1
import BusinessSession
import DataLibrary
import Foundation
import PresentationTools

/// The player's session as Run the BIOS and a game's opening job power it on in the personal build: with
/// the BIOS's putchar output captured into the TTY as Settings › Personal's option says at that power-on,
/// through the session's `powerOn(bios:exe:capturesBIOSPutchar:)` (ADR 0026). Reset powers on as the run
/// did; every other control is the session's own. The player drives the session itself.
struct PutcharPowerOn: ConsoleSessionPowerControls {
    /// The player's session.
    let session: ConsoleSession<ContinuousClock>
    /// Whether a power-on keeps the BIOS's putchar output: Settings › Personal's option, read at each one.
    let capturesBIOSPutchar: @MainActor @Sendable () -> Bool

    func powerOn(bios: [UInt8], exe: PSEXE?) async throws(PS1Error) {
        let captures = await capturesBIOSPutchar()
        try await session.powerOn(bios: bios, exe: exe, capturesBIOSPutchar: captures)
    }

    var snapshot: ConsoleSessionSnapshot {
        get async { await session.snapshot }
    }

    func pause() async { await session.pause() }
    func resume() async { await session.resume() }
    func reset() async { await session.reset() }
    func stop() async { await session.stop() }
    func snapshots() async -> AsyncStream<ConsoleSessionSnapshot> { await session.snapshots() }
    func vramSnapshot() async -> [UInt16]? { await session.vramSnapshot() }
}

extension iStationApp {
    /// The personal build's own Traces folder, where recordings write unless Settings › Personal chooses
    /// another: in its own Application Support folder, `local.istation.macos.personal`, which the
    /// unsandboxed personal build reaches as its own (ADR 0025 §6). A recording makes it when it starts.
    static var tracesFolder: URL {
        dataFolder.appendingPathComponent("Traces", isDirectory: true)
    }

    /// The person's home folder as a URL, which the Trace tab's command writes its paths from as "$HOME".
    static var tracesHome: URL? {
        homeFolder.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    /// The BIOS a recording powers on with: the library's kept BIOS, where its bookmark leads now, read
    /// when a recording starts the way Run the BIOS reads it (`readBIOS(_:expectedSize:)`); nil while none
    /// is kept, or its bookmark leads nowhere.
    static func traceBIOS(_ record: BIOSRecord?) -> TraceBIOS? {
        guard let record, let resolved = try? KeptFile.resolve(record.bookmark) else { return nil }
        return TraceBIOS(url: resolved.url) {
            try KeptFileReader().readBIOS(record, expectedSize: PS1Bus.biosSize).bytes
        }
    }
}
#endif
