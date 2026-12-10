// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import AppKit
import BusinessSession
import DataLibrary
import Foundation
import PresentationAcknowledgements
import PresentationBIOS
import PresentationLibrary
import PresentationPlayer
import PresentationSettings
import PresentationShortcuts
import PresentationStyles
#if PERSONAL_BUILD
import PresentationTools
#endif
import SwiftUI

/// The macOS app: one main window — Welcome until a BIOS is kept, then the library, its sidebar's places
/// the games and the BIOS pane (and in the personal build the Tools pane), and the player while a run
/// plays, with its toolbar (and in the personal build its debug drawer) — and over it the Keyboard
/// Shortcuts sheet (⌘/); the acknowledgements window (⌥⌘A), the standard About panel, and Settings (⌘,),
/// the two windows closing on Esc. The menu bar is the Layout board's: iStation, File, View, Game,
/// Console, in the personal build Tools, and Help, every key from the design's shortcut list. Every window
/// draws in the theme and at the text size Settings holds. The composition root: it builds the library,
/// the console sessions, the settings and the view-models, and holds no logic.
@main
struct iStationApp: App {
    /// The player's console session, paced by the system's clock. The player drives it; Run the BIOS
    /// (5c) and a PS-EXE's opening job (5d) power it on.
    private let session: ConsoleSession<ContinuousClock>
    /// The BIOS check's own console session: the player follows its session across a stop, so a check
    /// on that one would take the window.
    private let checkSession: ConsoleSession<ContinuousClock>
    @State private var player: PlayerViewModel
    @State private var pane: BIOSPaneViewModel
    @State private var check: BIOSCheckViewModel
    @State private var library: LibraryViewModel
    @State private var acknowledgements = AcknowledgementsViewModel(entries: Acknowledgement.bundled(for: "macOS"))
    /// The settings, kept in the app's own defaults: the theme and text size every window draws in.
    @State private var settings: SettingsViewModel
    /// The Keyboard Shortcuts sheet, over the main window.
    @State private var shortcuts: KeyboardShortcutsViewModel
    #if PERSONAL_BUILD
    /// The personal build's Tools pane — the library's Tools place and the player's debug drawer — over
    /// the player's session, recording into Settings › Personal's trace folder with the library's BIOS.
    @State private var personalTools: ToolsViewModel
    #endif
    /// Applies the theme to the app at launch, on every change and when Increase Contrast changes.
    private let themeApplier: ThemeApplier

    init() {
        // One item holds ⌃⌘F: the View menu's Enter Full Screen, the player's, so AppKit adds none of its
        // own. Registered, so nothing is written to the app's defaults.
        UserDefaults.standard.register(defaults: ["NSFullScreenMenuItemEverywhere": false])
        let themeApplier = ThemeApplier()
        #if PERSONAL_BUILD
        // The recorder writes into the app's own Traces folder until Settings › Personal chooses another.
        let recorder = TraceRecorderViewModel(folder: Self.tracesFolder, home: Self.tracesHome, bios: nil)
        let settings = SettingsViewModel(
            store: UserDefaultsSettingsStore(defaults: .standard), defaultTraceFolder: Self.tracesFolder, home: Self.homeFolder,
            // Show in Finder makes the folder first, here in the app, which alone may write in its own data folder.
            makeTraceFolder: { folder in try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) },
            onThemeChange: { theme in themeApplier.apply(theme) },
            onTraceFolderChange: { folder in recorder.folder = folder }
        )
        recorder.folder = settings.traceFolder ?? Self.tracesFolder
        #else
        let settings = SettingsViewModel(store: UserDefaultsSettingsStore(defaults: .standard)) { theme in
            themeApplier.apply(theme)
        }
        #endif
        themeApplier.start(with: settings.theme)
        let session = ConsoleSession()
        let checkSession = ConsoleSession()
        // One library.json, kept by the BIOS screens and the library alike.
        let store = LibraryStore(url: Self.libraryURL)
        // Settings › Video reaches the player through the app, read as the screen draws: the player
        // imports no Settings, and a change draws the picture again at once.
        let video: @MainActor () -> PlayerVideo = {
            PlayerVideo(
                scale: settings.pictureScale, shape: settings.pictureShape,
                smoothing: settings.smoothsPicture, showsFrameCounter: settings.showsFrameCounter
            )
        }
        #if PERSONAL_BUILD
        // Settings › Personal reaches the player and the session's power-on through the app: a run opens
        // with the debug drawer, and keeps the BIOS's putchar output, as its options say at the time.
        let player = PlayerViewModel(session: session, video: video, screenshots: Self.screenshotsFolder, opensDebugDrawer: { settings.showsDebugDrawer })
        let starter: any ConsoleSessionPowerControls = PutcharPowerOn(session: session) { settings.keepsBIOSPutchar }
        // A recording's job sheet covers the library as its own sheets do.
        let isRecording: @MainActor () -> Bool = { recorder.isShowingJob }
        #else
        let player = PlayerViewModel(session: session, video: video, screenshots: Self.screenshotsFolder)
        let starter: any ConsoleSessionPowerControls = session
        let isRecording: @MainActor () -> Bool = { false }
        #endif
        let pane = BIOSPaneViewModel(storage: LibraryBIOSStorage(store: store), session: starter, home: Self.homeFolder) { run in
            player.started(PlayerRun(biosFileName: run.fileName, biosSize: run.size))
        }
        let check = BIOSCheckViewModel(session: checkSession, storage: LibraryBIOSStorage(store: store), onKept: { record in
            pane.kept(record)
        })
        // The Keyboard Shortcuts sheet opens only while nothing else is open over the window, which it
        // asks of the library and the player once they exist.
        let window = WindowCover()
        let shortcuts = KeyboardShortcutsViewModel { window.isCovered() }
        // The BIOS check's chooser and sheet, the BIOS pane's alert, Run the BIOS while the pane reads the
        // BIOS, and the Keyboard Shortcuts sheet cover the library as its own do: so nothing of the library
        // powers on the session meanwhile.
        let library = LibraryViewModel(
            storage: LibraryStoreStorage(store: store), session: starter, home: Self.homeFolder,
            isCovered: { check.isChoosingFile || check.isShowingJob || pane.alert != nil || pane.isStarting || shortcuts.isShowing || isRecording() },
            onRun: { run in
                player.started(PlayerRun(
                    biosFileName: run.biosFileName, biosSize: run.biosSize,
                    program: PlayerRun.Program(name: run.name, fileName: run.fileName)
                ))
            },
            onBIOSMoved: { pane.kept($0) }
        )
        window.isCovered = { !library.canAct || player.alert != nil }
        self.session = session
        self.checkSession = checkSession
        _player = State(initialValue: player)
        _pane = State(initialValue: pane)
        _check = State(initialValue: check)
        _library = State(initialValue: library)
        _settings = State(initialValue: settings)
        _shortcuts = State(initialValue: shortcuts)
        #if PERSONAL_BUILD
        // A recording powers on with the library's kept BIOS, which MainWindow hands on as it changes.
        recorder.bios = Self.traceBIOS(pane.record)
        _personalTools = State(initialValue: ToolsViewModel(session: session, recorder: recorder))
        #endif
        self.themeApplier = themeApplier
    }

    var body: some Scene {
        // One window, one console at a time: a single `Window`, not a group, so neither File › New
        // nor the tab bar's + opens a second window over the same player.
        Window(Self.windowTitle, id: Self.mainWindowID) {
            MainWindow(player: player, pane: pane, check: check, library: library, shortcuts: shortcuts, idleTitle: Self.windowTitle)
                #if PERSONAL_BUILD
                // The Tools pane, which the main window mounts as the library's Tools place and the
                // player's debug drawer.
                .environment(personalTools)
                #endif
                .appliesSettings(settings)
        }
        .defaultSize(width: Metrics.mac.windowWidth, height: Metrics.mac.windowHeight)
        .commands {
            AppMenuCommands(settings: settings)
            PlayerCommands(viewModel: player, isActive: { MainWindow.playerShows(player: player, library: library) && !shortcuts.isShowing }) {
                LibraryMenuItem.play(library) { showsLibrary }
                Divider()
            }
            BIOSCommands(check: check, pane: pane, isPlaying: { player.isPlaying || !library.canAct }) {
                LibraryMenuItem.place(.bios, of: library) { showsLibrary }
            }
            LibraryCommands(library: library, isShown: { pane.hasBIOS }, isActive: { showsLibrary })
            KeyboardShortcutsCommands(viewModel: shortcuts, windowID: Self.mainWindowID)
            #if PERSONAL_BUILD
            // The personal build's Tools menu, after Console, as the Layout board's MENUS has it: Tools (⌘7),
            // its first item, brings it; the player's Debug Drawer (⌥⌘D); and Record a Trace… (⇧⌘R),
            // which shows the Tools place first.
            CommandMenu(Shortcut.Menu.tools.title) {
                LibraryMenuItem.place(.tools, of: library) { showsLibrary }
                DebugDrawerMenuItem(viewModel: player) { MainWindow.playerShows(player: player, library: library) && !shortcuts.isShowing }
                RecordTraceMenuItem(tools: personalTools, isActive: { showsLibrary && library.canAct }) { library.go(to: .tools) }
            }
            #endif
        }

        // Esc closes the two window scenes beside the main one, as the design's Esc closes any open window.
        Window(AcknowledgementsText.title, id: AppMenuCommands.acknowledgementsWindowID) {
            AcknowledgementsView(viewModel: acknowledgements)
                .appliesSettings(settings)
                .closesOnEscape(windowID: AppMenuCommands.acknowledgementsWindowID)
        }

        // Settings… (⌘,) in the app menu comes with the scene.
        Settings {
            SettingsView(viewModel: settings)
                .appliesSettings(settings)
                .closesOnEscape(windowID: nil)
        }
    }

    /// Whether the library holds the window: a BIOS is kept and no run has taken the window.
    private var showsLibrary: Bool {
        MainWindow.showsLibrary(player: player, pane: pane, library: library)
    }

    /// The main window's identifier.
    static let mainWindowID = "main"

    /// The window title while nothing plays says which routine built the app; while a run plays the
    /// player names it there instead, as the design does.
    static var windowTitle: String {
        #if PERSONAL_BUILD
        "iStation — Personal build"
        #else
        "iStation"
        #endif
    }

    /// This build's own data folder, in its Application Support folder: under the personal build's own
    /// identifier, `local.istation.macos.personal`, unsandboxed, and inside the App Store build's
    /// container (ADR 0025 §6).
    static var dataFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent(Bundle.main.bundleIdentifier ?? "local.istation.macos", isDirectory: true)
    }

    /// The library, `library.json`, in this build's own data folder.
    static var libraryURL: URL {
        dataFolder.appendingPathComponent("library.json")
    }

    /// Save Screenshot's folder, `Screenshots`, in this build's own data folder beside `library.json` (and
    /// the personal build's `Traces`): inside the App Store build's container, whose entitlements gain
    /// nothing for it, and in the personal build's `local.istation.macos.personal`. The player makes it
    /// with the first screenshot.
    static var screenshotsFolder: URL {
        dataFolder.appendingPathComponent("Screenshots", isDirectory: true)
    }

    /// The person's own home folder, so the BIOS pane and the library write the folders in it from "~" —
    /// the account's, not the App Store build's container, which the sandbox reports as home.
    static var homeFolder: String? {
        guard let account = getpwuid(getuid()), let home = account.pointee.pw_dir else { return nil }
        return String(cString: home)
    }
}

/// The main window's content: the player while a run plays, else the library once a BIOS is kept, else
/// Welcome. The library keeps the window while a PS-EXE's opening job shows, though the player's session
/// is already running, until the job hands the run to the player. The check's chooser and sheet, the
/// Keyboard Shortcuts sheet and the window's full screen sit around all three, so a check that keeps a
/// BIOS outlasts Welcome and lands on the library, and a run that ends in full screen leaves it.
struct MainWindow: View {
    let player: PlayerViewModel
    let pane: BIOSPaneViewModel
    let check: BIOSCheckViewModel
    let library: LibraryViewModel
    let shortcuts: KeyboardShortcutsViewModel
    let idleTitle: String
    #if PERSONAL_BUILD
    /// The Tools pane, which the app hands in: the library's Tools place, and the debug drawer's values
    /// and TTY.
    @Environment(ToolsViewModel.self) private var personalTools
    #endif
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if Self.playerShows(player: player, library: library) {
                PlayerView(viewModel: player)
                    .playerChrome(player, idleTitle: idleTitle)
                    #if PERSONAL_BUILD
                    // The drawer's content is the Tools pane's, which the player can't import; it follows
                    // the player's session while it shows.
                    .playerDebugDrawer(player, tty: { personalTools.ttyText }) {
                        ConsoleValuesGrid(personalTools.special, columns: 2, style: .caption)
                            .task { await personalTools.follow() }
                    }
                    // The VRAM tab reads VRAM each time a run pauses — Stop asks first, pausing — for the
                    // pane, which shows only once the run has stopped and its console, VRAM and all, gone.
                    .task { await personalTools.vram.follow() }
                    #endif
            } else if pane.hasBIOS {
                LibraryView(viewModel: library) {
                    BIOSPaneView(viewModel: pane, check: check)
                } toolsPane: {
                    // Nothing in an App Store build, which has no Tools place.
                    #if PERSONAL_BUILD
                    ToolsView(tools: personalTools)
                    #endif
                }
            } else {
                WelcomeView(check: check) { openWindow(id: AppMenuCommands.acknowledgementsWindowID) }
                    .navigationTitle(idleTitle)
            }
        }
        #if PERSONAL_BUILD
        // A recording powers on with the BIOS the library keeps now: Choose Another BIOS…, or a moved one.
        .onChange(of: pane.record) { _, record in personalTools.recorder.bios = iStationApp.traceBIOS(record) }
        #endif
        .biosCheck(check)
        .keyboardShortcutsSheet(shortcuts)
        .playerFullScreen(player)
        .toolbarBackground(Palette.toolbar, for: .windowToolbar)
        .frame(minWidth: Metrics.mac.windowMinWidth, minHeight: Metrics.mac.windowMinHeight - Metrics.mac.toolbar)
    }

    /// Whether the player holds the window: a run plays, and no opening job is still handing one over or
    /// stopping the console of one it cancelled.
    static func playerShows(player: PlayerViewModel, library: LibraryViewModel) -> Bool {
        library.playerHoldsWindow(whilePlaying: player.isPlaying)
    }

    /// Whether the library holds the window: a BIOS is kept and the player doesn't hold it.
    static func showsLibrary(player: PlayerViewModel, pane: BIOSPaneViewModel, library: LibraryViewModel) -> Bool {
        pane.hasBIOS && !playerShows(player: player, library: library)
    }
}

/// What the main window has open over it, for the Keyboard Shortcuts sheet, which opens only over
/// nothing: set once the library and the player it asks exist, since the library asks the sheet too.
@MainActor
final class WindowCover {
    /// Whether a sheet, chooser or alert other than the Keyboard Shortcuts sheet is open over the window.
    var isCovered: @MainActor () -> Bool = { false }
}

/// The app menu as the Layout board gives it: About iStation, the standard About panel with the version
/// and the build routine; Acknowledgements… (⌥⌘A); then Settings… (⌘,), which the Settings scene brings
/// with its key, Hide and Quit, the system's.
struct AppMenuCommands: Commands {
    /// The acknowledgements window's identifier.
    static let acknowledgementsWindowID = "acknowledgements"

    let settings: SettingsViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(About.menuItem) { AboutPanel.show(textSize: settings.textSize) }
            Button(AcknowledgementsText.menuItem) { openWindow(id: Self.acknowledgementsWindowID) }
                .shortcut(.acknowledgements)
        }
    }
}
