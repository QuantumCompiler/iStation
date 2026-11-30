// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

/// What the player drives once a console session is running: pause, resume, reset, stop, and the
/// snapshots to show; and, in personal builds, what the Tools pane reads of it too, VRAM among it.
/// Powering on is the starter's (the BIOS check, the library's opening job), not the player's.
/// `ConsoleSession` is the real one; the player's and the Tools pane's previews and tests use a fake.
public protocol ConsoleSessionControls: Sendable {
    /// Holds the frame: frames wait until `resume()`. Nothing unless running.
    func pause() async

    /// Runs frames again from the held frame, 60 a second. Nothing unless paused.
    func resume() async

    /// Powers on again with the same BIOS, gives the same PS-EXE to `boot(exe:)` again, and runs from
    /// frame 0 — a paused session too. Nothing unless running or paused.
    func reset() async

    /// Ends the run loop and releases the console; every snapshot stream finishes with the stopped
    /// snapshot. The BIOS and disc files are left as they are, and nothing is saved.
    func stop() async

    /// A stream of the session's snapshots, the current one first, then one each frame and each change
    /// of state; a slow reader gets the latest. It finishes at the next `stop()`, after the stopped
    /// snapshot, so a reader that goes on following the session takes a new stream after a stop.
    func snapshots() async -> AsyncStream<ConsoleSessionSnapshot>

    #if PERSONAL_BUILD
    /// VRAM's 1024 × 512 halfwords now, between frames, row by row (`y * 1024 + x`), copied on demand for
    /// the Tools pane: 1 MB, so asked for when wanted, never streamed. Nil while no console runs: before
    /// power-on and once stopped. Personal builds only (ADR 0026).
    func vramSnapshot() async -> [UInt16]?
    #endif
}
