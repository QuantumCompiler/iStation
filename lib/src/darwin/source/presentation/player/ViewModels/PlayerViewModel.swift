// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessSession
import CoreGraphics
import Foundation
import Observation
import PresentationStyles

/// The player: what the console session is doing, as the screen, its toolbar and the Game menu show
/// it, and what a person can do to it — pause, resume, reset, stop, full screen.
///
/// The player doesn't power the console on: whatever starts a run (5c's Run the BIOS, 5d's opening job)
/// powers the session on and calls `started(_:)` with the files it used, and from then on the player
/// follows the session's snapshots, here on the main actor. Reset and Stop ask first, as the
/// design does: asking pauses a running game, and the alert's Details name the exact call.
@MainActor
@Observable
public final class PlayerViewModel {
    /// Each visibly different state of the player.
    public enum State: Equatable, Sendable {
        /// No BIOS or game has been chosen, and the console has nothing to run.
        case nothingLoaded
        /// The console runs frames: the screen draws its picture, or counts them until it has one.
        case running
        /// The console holds its frame until the person resumes.
        case paused
        /// The run has ended and the console is released: nothing runs until something starts again.
        case stopped
    }

    /// Which question is open, Reset's or Stop's.
    public enum Confirmation: Equatable, Sendable {
        /// "Reset the console?"
        case reset
        /// "Stop the BIOS?" or "Stop playing …?"
        case stop
    }

    /// What the screen shows.
    public private(set) var state: State = .nothingLoaded
    /// What the run plays, as its starter told the player; nil until a run starts.
    public private(set) var run: PlayerRun?
    /// Frames the console has run since power-on, as the session last reported.
    public private(set) var frame = 0
    /// Frames run over the last whole second of running, as the session measured them; 0 until a
    /// second has run, and while paused.
    public private(set) var framesPerSecond: Double = 0
    /// The console's latest picture, as the session last reported it, for `FrameView` to draw: nil
    /// before the first frame and while the display is disabled, when the screen says "No picture yet".
    /// Kept while paused and once stopped, as the session keeps it.
    public private(set) var picture: FramePicture?
    /// Whether the player fills the screen, its toolbar hidden and its HUD carrying the controls.
    public private(set) var isFullScreen = false
    /// The question Reset or Stop is asking, while its alert is open.
    public private(set) var confirmation: Confirmation?
    #if PERSONAL_BUILD
    /// Whether the debug drawer shows beside the screen (personal builds only, ADR 0026): as Settings ›
    /// Personal says when a run starts, then as ⌥⌘D and the toolbar's Debug drawer leave it.
    public private(set) var isShowingDebugDrawer = false
    /// Whether a run opens with the debug drawer: Settings › Personal's option, which the app reads, so
    /// the player imports no Settings. Read at each run's start.
    @ObservationIgnored private var opensDebugDrawer: @MainActor () -> Bool = { false }
    #endif

    /// What the last Save Screenshot says, while its toast shows: where the screenshot went, or that it
    /// couldn't be saved. Nil once the toast has gone.
    public private(set) var screenshotToast: ScreenshotToast?

    /// Settings › Video as it is now, which the app hands in: read each time the screen draws, so the
    /// player imports no Settings, and a change, which the app's observed settings make the screen draw
    /// again for, shows at once.
    @ObservationIgnored private let video: @MainActor () -> PlayerVideo
    /// The app's own Screenshots folder, which the app resolves in its own data folder and hands in, so
    /// nothing in the package reaches the home folder; nil where the app has no Save Screenshot.
    @ObservationIgnored private let screenshots: URL?
    /// The time a screenshot is named for: now, unless a test says otherwise.
    @ObservationIgnored var now: @Sendable () -> Date = { Date() }

    private let session: any ConsoleSessionControls
    /// The task following the session's snapshots for the current run.
    @ObservationIgnored private var following: Task<Void, Never>?
    /// The last control sent: each waits for the one before, so they reach the session in order.
    @ObservationIgnored private var commands: Task<Void, Never>?
    /// The screenshot being written, off the main actor.
    @ObservationIgnored private var writing: Task<Void, Never>?

    /// A player for `session`, with nothing loaded until a run starts, drawing the picture as `video`
    /// says — Settings › Video, which the app hands in — or by its defaults, and saving screenshots into
    /// `screenshots`, the app's own Screenshots folder, which the app hands in: without one, there is no
    /// Save Screenshot.
    public init(
        session: any ConsoleSessionControls, video: @escaping @MainActor () -> PlayerVideo = { .default },
        screenshots: URL? = nil
    ) {
        self.session = session
        self.video = video
        self.screenshots = screenshots
    }

    #if PERSONAL_BUILD
    /// A player for `session`, drawing as `video` says and saving screenshots into `screenshots`, whose
    /// runs open with the debug drawer while `opensDebugDrawer` says so — Settings › Personal's "Show the
    /// debug drawer while playing", which the app hands in. Personal builds only; a player made with
    /// `init(session:video:screenshots:)` — the iOS app's, which has no drawer, and the previews' — opens
    /// without it.
    public convenience init(
        session: any ConsoleSessionControls, video: @escaping @MainActor () -> PlayerVideo = { .default },
        screenshots: URL? = nil, opensDebugDrawer: @escaping @MainActor () -> Bool
    ) {
        self.init(session: session, video: video, screenshots: screenshots)
        self.opensDebugDrawer = opensDebugDrawer
    }
    #endif

    deinit {
        // The follow holds the session, and a paused session sends no snapshot that would end it, so a
        // player let go stops following and its session can go too.
        following?.cancel()
    }

    // MARK: - Starting

    /// Tells the player a run has started, or is about to: the session is powered on with `run`'s BIOS
    /// and, for a PS-EXE, booted with its program. From here on the player follows the session's
    /// snapshots, across a stop too: a stop finishes every snapshot stream, so the player then takes the
    /// session's next one and shows whatever powers on after it. Called by whatever starts the console
    /// once it has powered the session on — Run the BIOS right after, the library's opening job once the
    /// program has booted — or just before; a run started while another plays replaces it, whether the
    /// starter stops the old run first or not.
    public func started(_ run: PlayerRun) {
        self.run = run
        confirmation = nil
        #if PERSONAL_BUILD
        isShowingDebugDrawer = opensDebugDrawer()
        #endif
        following?.cancel()
        let session = self.session
        following = Task { [weak self] in
            while !Task.isCancelled {
                for await snapshot in await session.snapshots() {
                    guard let self, !Task.isCancelled else { return }
                    self.show(snapshot)
                }
                // The stream finished. A stop finishes it after its stopped snapshot: follow the next
                // stream, so a power-on after the stop is seen. Otherwise the session has gone.
                guard let self, self.state == .stopped else { return }
            }
        }
    }

    /// Shows what `snapshot` says the session is doing. A run that ends closes any open question and
    /// leaves full screen.
    func show(_ snapshot: ConsoleSessionSnapshot) {
        let wasPlaying = isPlaying
        let state = State(snapshot.state)
        // A snapshot arrives every frame: only what changed is set, so only what reads it redraws.
        if self.state != state { self.state = state }
        if frame != snapshot.frame { frame = snapshot.frame }
        if framesPerSecond != snapshot.framesPerSecond { framesPerSecond = snapshot.framesPerSecond }
        // A still picture isn't drawn again: a new one is known by the frame it was cut at, one number
        // compared, never its bytes.
        if picture?.frame != snapshot.picture?.frame { picture = snapshot.picture.map(FramePicture.init) }
        if !isPlaying {
            confirmation = nil
            if wasPlaying { isFullScreen = false }
        }
    }

    // MARK: - Intents

    /// Holds the frame. Only while running, with no question open.
    public func pause() {
        guard canPause else { return }
        send { await $0.pause() }
    }

    /// Runs frames again from the held frame. Only while paused, with no question open.
    public func resume() {
        guard canResume else { return }
        send { await $0.resume() }
    }

    /// Pauses a running game or resumes a paused one: ⌘P, and the Pause or Resume button.
    public func togglePause() {
        if state == .paused { resume() } else { pause() }
    }

    /// Asks before resetting, pausing a running game while the alert is open. Only while playing.
    public func askToReset() {
        ask(.reset)
    }

    /// Asks before stopping, pausing a running game while the alert is open. Only while playing.
    public func askToStop() {
        ask(.stop)
    }

    /// Goes ahead with the open question: Reset powers the console on again and runs it from frame 0,
    /// booting the same PS-EXE; Stop ends the run loop and releases the console, saving nothing.
    public func confirm() {
        guard let confirmation else { return }
        self.confirmation = nil
        switch confirmation {
        case .reset: send { await $0.reset() }
        case .stop: send { await $0.stop() }
        }
    }

    /// Closes the open question and changes nothing: a game the question paused stays paused, as the
    /// design has it.
    public func cancel() {
        confirmation = nil
    }

    /// Enters or leaves full screen: ⌃⌘F, and the Full screen button. Only while playing, or to leave.
    public func toggleFullScreen() {
        guard canToggleFullScreen else { return }
        isFullScreen.toggle()
    }

    /// Leaves full screen: Esc, and the HUD's Exit full screen button.
    public func exitFullScreen() {
        isFullScreen = false
    }

    /// Follows the window into or out of full screen when the system takes it there — its green
    /// button, the View menu — so the player's look and its menus agree with the window.
    public func fullScreenDidChange(_ isFullScreen: Bool) {
        self.isFullScreen = isFullScreen
    }

    /// Save Screenshot (⇧⌘S): writes the picture on screen now as a PNG into the app's Screenshots folder,
    /// off the main actor, then the toast says where, with Show in Finder, or that it couldn't be saved.
    /// Only while a run plays with a picture, no question open, and the app handed in a folder.
    public func saveScreenshot() {
        guard canSaveScreenshot, let picture, let folder = screenshots else { return }
        let name = self.name
        let date = now()
        let previous = writing
        writing = Task { [weak self] in
            await previous?.value
            let written = await Task.detached(priority: .userInitiated) { () -> Result<URL, Screenshot.Failure> in
                Result { () throws(Screenshot.Failure) in try Screenshot.write(picture, named: name, at: date, into: folder) }
            }.value
            switch written {
            case .success(let url): self?.screenshotSaved(at: url)
            case .failure: self?.screenshotFailed()
            }
        }
    }

    /// Takes the toast away: once its time is up, as the screen counts it, unless a later one stands in
    /// its place, which `toast` tells apart.
    public func dismissScreenshotToast(_ toast: ScreenshotToast) {
        if screenshotToast == toast { screenshotToast = nil }
    }

    /// Says the screenshot at `url` was saved: the toast naming it, with Show in Finder.
    func screenshotSaved(at url: URL) {
        screenshotToast = .saved(url)
    }

    /// Says the screenshot couldn't be written: the toast in plain words, with no button.
    func screenshotFailed() {
        screenshotToast = .couldNotSave
    }

    /// Waits until every screenshot asked for so far has been written, or has failed; the tests' way to know.
    func screenshotsWritten() async {
        await writing?.value
    }

    #if PERSONAL_BUILD
    /// Shows or hides the debug drawer: ⌥⌘D, and the toolbar's Debug drawer (personal builds only). Only
    /// while playing, with no question open, as the design's key acts; until the next run starts, which
    /// opens it as Settings › Personal says.
    public func toggleDebugDrawer() {
        guard canToggleDebugDrawer else { return }
        isShowingDebugDrawer.toggle()
    }

    /// Whether the debug drawer's command applies: playing, with no question open.
    public var canToggleDebugDrawer: Bool { isPlaying && confirmation == nil }
    #endif

    // MARK: - What the screen shows

    /// The console's name.
    public var consoleName: String { PS1Console.name }

    /// What the screen says in the current state: what's happening while nothing plays, and why
    /// there's no picture while the console runs.
    public var message: String {
        switch state {
        case .nothingLoaded: "Nothing to play yet."
        case .running, .paused: "This build runs the console but can’t show its picture yet."
        case .stopped: "Stopped. Nothing is running."
        }
    }

    /// Whether a run is under way, running or paused: the HUD and the frame count show.
    public var isPlaying: Bool { state == .running || state == .paused }

    /// Whether the paused overlay with Resume shows: while paused, unless an alert stands in for it.
    public var showsPausedOverlay: Bool { state == .paused && confirmation == nil }

    /// What the HUD names: the program's name, or "BIOS" while the BIOS runs alone.
    public var name: String { run?.program?.name ?? "BIOS" }

    /// The window's title while a run plays, as the design's toolbar names it: the program's name, or
    /// "BIOS". Nil while nothing plays, when the window keeps the app's own title.
    public var windowTitle: String? { isPlaying ? name : nil }

    /// The HUD's status chip while playing: "Running" or "Paused".
    public var statusText: String { state == .paused ? "Paused" : "Running" }

    /// The frame count, grouped by thousands: "1,234".
    public var frameText: String { Figures.grouped(frame) }

    /// The HUD's frame counter: "Frame 1,234".
    public var hudFrameText: String { "Frame " + frameText }

    /// Whether the HUD shows its frame counter: as Settings › Video says.
    public var showsFrameCounter: Bool { video().showsFrameCounter }

    // MARK: - The picture

    /// Whether the picture is smoothed, bilinear, rather than nearest-neighbour: as Settings › Video says.
    public var smoothing: Bool { video().smoothing }

    /// Where the picture is drawn in a screen `content` in size, as Settings › Video's scale and shape
    /// say (`PictureLayout`); nil while there is no picture, when the screen says "No picture yet".
    public func pictureFrame(in content: CGSize) -> CGRect? {
        guard let picture else { return nil }
        let video = video()
        return PictureLayout.frame(of: picture.geometry, in: content, scale: video.scale, shape: video.shape)
    }

    /// What VoiceOver says of the picture drawn `size` in points, as the design's label has it: "The
    /// game’s picture, 320 by 240 pixels, shown 869 by 652"; empty while there is no picture.
    public func pictureLabel(shown size: CGSize) -> String {
        guard let geometry = picture?.geometry else { return "" }
        return "The game’s picture, \(geometry.width) by \(geometry.height) pixels, shown \(Int(size.width.rounded())) by \(Int(size.height.rounded()))"
    }

    /// The frames per second as the HUD shows them at the Today level: "60 per second" while running,
    /// "paused" while paused; nil before the session has measured a whole second, and while nothing plays.
    public var framesPerSecondText: String? {
        switch state {
        case .running: measuredRate.map { "\($0) per second" }
        case .paused: "paused"
        case .nothingLoaded, .stopped: nil
        }
    }

    /// The line under the "No picture yet" panel's frame count: "frames run · 60 per second".
    public var framesRunCaption: String {
        framesPerSecondText.map { "frames run · \($0)" } ?? "frames run"
    }

    /// The window's subtitle while playing: "Running · frame 1,234 · 60 frames a second", or
    /// "Paused · frame 1,234"; empty while nothing plays.
    public var statusLine: String {
        guard isPlaying else { return "" }
        var parts = [statusText, "frame " + frameText]
        if state == .running, let rate = measuredRate { parts.append("\(rate) frames a second") }
        return parts.joined(separator: " · ")
    }

    /// The open question's alert, its Details naming the run's own files; nil while none is open.
    public var alert: PlayerAlert? {
        guard let confirmation, let run else { return nil }
        switch confirmation {
        case .reset:
            let boot = run.program.map { "\nthen boot(exe:) with \($0.fileName)" } ?? ""
            return PlayerAlert(
                title: "Reset the console?",
                message: (run.program == nil ? "The game" : "The program") + " starts again from the beginning. Anything you haven’t saved is lost.",
                details: "PS1Console.powerOn(bios:) with \(run.biosFileName) (\(Figures.grouped(run.biosSize)) bytes)" + boot,
                confirmTitle: "Reset"
            )
        case .stop:
            return PlayerAlert(
                title: run.program.map { "Stop playing \($0.name)?" } ?? "Stop the BIOS?",
                message: "Anything you haven’t saved is lost.",
                details: "Ends the console’s run loop and releases it. The disc image and your BIOS aren’t changed.",
                confirmTitle: "Stop"
            )
        }
    }

    // MARK: - Which controls apply

    /// Whether Pause applies: running, with no question open.
    public var canPause: Bool { state == .running && confirmation == nil }

    /// Whether Resume applies: paused, with no question open.
    public var canResume: Bool { state == .paused && confirmation == nil }

    /// Whether the Pause or Resume command applies.
    public var canTogglePause: Bool { canPause || canResume }

    /// The Pause or Resume command's title: "Resume" while paused, "Pause" otherwise.
    public var pauseTitle: String { state == .paused ? "Resume" : "Pause" }

    /// Whether Reset applies: playing, with no question open.
    public var canReset: Bool { isPlaying && confirmation == nil }

    /// Whether Stop applies: playing, with no question open.
    public var canStop: Bool { isPlaying && confirmation == nil }

    /// Whether the full-screen command applies: playing, or full screen already and able to leave,
    /// with no question open.
    public var canToggleFullScreen: Bool { confirmation == nil && (isPlaying || isFullScreen) }

    /// The full-screen command's title in the Game menu.
    public var fullScreenTitle: String { isFullScreen ? "Exit Full Screen" : "Enter Full Screen" }

    /// Whether the app has a Save Screenshot at all: it handed in a Screenshots folder.
    public var offersScreenshots: Bool { screenshots != nil }

    /// Whether Save Screenshot applies: the app handed in a folder, a run plays with a picture on screen,
    /// and no question is open.
    public var canSaveScreenshot: Bool { offersScreenshots && isPlaying && picture != nil && confirmation == nil }

    // MARK: - Helpers

    /// The frames per second as a whole number, once the session has measured a second.
    private var measuredRate: Int? {
        framesPerSecond > 0 ? Int(framesPerSecond.rounded()) : nil
    }

    /// Opens `question`, pausing the game while it asks, as the design does. The pause goes even when
    /// the last snapshot said paused: a Resume sent before it may not have reached the session yet, and
    /// the session's pause does nothing unless running, so the game is held under the alert either way.
    private func ask(_ question: Confirmation) {
        guard isPlaying, confirmation == nil else { return }
        confirmation = question
        send { await $0.pause() }
    }

    /// Sends a control to the session after every control sent before it.
    private func send(_ control: @escaping @Sendable (any ConsoleSessionControls) async -> Void) {
        let previous = commands
        let session = self.session
        commands = Task {
            await previous?.value
            await control(session)
        }
    }

    /// Waits until every control sent so far has reached the session; the tests' way to know.
    func settled() async {
        await commands?.value
    }
}

extension PlayerViewModel.State {
    /// The player's state for a session's.
    init(_ state: ConsoleSessionSnapshot.State) {
        switch state {
        case .poweredOff: self = .nothingLoaded
        case .running: self = .running
        case .paused: self = .paused
        case .stopped: self = .stopped
        }
    }
}
