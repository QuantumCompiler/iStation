// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import Observation
import PresentationStyles

/// The Settings window: the picture's scale, shape and smoothing and the HUD's frame counter on the Video
/// tab, the theme and the text size on the Appearance tab, and in personal builds the Personal tab's options, kept in the store it is given and remembered with
/// the last tab shown. Every setting has a default, and a stored value that is missing or that this
/// version doesn't know reads as it, so an older install keeps loading. The app reads `theme` and
/// `textSize` to restyle itself: it is told of each new theme through `onThemeChange`, and draws its
/// windows at `textSize` (`appliesSettings(_:)`); it hands the Video tab's four to the player, which
/// reads them as it draws, so a change shows at once.
@MainActor
@Observable
public final class SettingsViewModel {
    /// The theme the app draws in: Match the system unless the person chose another.
    public private(set) var theme: Theme
    /// The text size the macOS app draws at: Medium unless the person chose another.
    public private(set) var textSize: TextSize
    /// The tab the window shows, and opens on next time.
    public private(set) var tab: SettingsTab
    /// How the player scales the picture: Fit the window unless the person chose Whole multiples.
    public private(set) var pictureScale: PictureScale
    /// The shape the player draws the picture in: TV shape (4:3) unless the person chose Square pixels.
    public private(set) var pictureShape: PictureShape
    /// Whether the player smooths the picture, bilinear rather than nearest-neighbour: off unless the
    /// person turned it on.
    public private(set) var smoothsPicture: Bool
    /// Whether the player's HUD shows the frame counter while playing: on unless the person turned it
    /// off, as the design has it.
    public private(set) var showsFrameCounter: Bool
    #if PERSONAL_BUILD
    /// Whether the player shows the debug drawer while a run plays (personal builds only; the drawer is
    /// 5f's). On unless the person turned it off, as the design has it.
    public private(set) var showsDebugDrawer: Bool
    /// Whether a run keeps what the BIOS prints through its putchar (personal builds only; the capture
    /// is 5f's). On unless the person turned it off, as the design has it.
    public private(set) var keepsBIOSPutchar: Bool
    /// Where the Tools pane's recordings write their traces (personal builds only): a folder chosen
    /// through the file picker, kept by its bookmark, else the app's own Traces folder; nil while the app
    /// hands in no folder of its own and none was chosen.
    public var traceFolder: URL? { chosenTraceFolder ?? defaultTraceFolder }
    /// Whether the file picker choosing the trace folder is open: Choose…, which the view binds
    /// `.fileImporter` to.
    public var isChoosingTraceFolder = false
    /// The folder chosen through the file picker and kept by its bookmark; nil for the app's own.
    private var chosenTraceFolder: URL?
    /// The app's own Traces folder, which the app hands in.
    @ObservationIgnored private var defaultTraceFolder: URL?
    /// The person's home folder, which the trace folder is written from as "~".
    @ObservationIgnored private var home: String?
    /// Told of each trace folder chosen, which the app hands to the Tools pane's recorder.
    @ObservationIgnored private var onTraceFolderChange: @MainActor (URL) -> Void = { _ in }
    /// Makes the trace folder, with its parents, for Show in Finder: the app hands in the file system's
    /// own, the previews one that makes nothing, as they write nowhere.
    @ObservationIgnored private var makeTraceFolder: @MainActor (URL) throws -> Void = { _ in }
    #endif

    @ObservationIgnored private let store: any SettingsStore
    @ObservationIgnored private let onThemeChange: @MainActor (Theme) -> Void

    /// The settings kept in `store`, telling `onThemeChange` of each theme chosen that differs from the
    /// one before; the app applies it there (`ThemeApplication`).
    public init(store: any SettingsStore, onThemeChange: @escaping @MainActor (Theme) -> Void = { _ in }) {
        self.store = store
        self.onThemeChange = onThemeChange
        theme = store.string(forKey: Key.theme).flatMap(Theme.init(rawValue:)) ?? .default
        textSize = store.string(forKey: Key.textSize).flatMap(TextSize.init(rawValue:)) ?? .default
        tab = store.string(forKey: Key.tab).flatMap(SettingsTab.init(rawValue:)) ?? .default
        pictureScale = store.string(forKey: Key.pictureScale).flatMap(PictureScale.init(rawValue:)) ?? .default
        pictureShape = store.string(forKey: Key.pictureShape).flatMap(PictureShape.init(rawValue:)) ?? .default
        smoothsPicture = store.bool(forKey: Key.smoothing) ?? false
        showsFrameCounter = store.bool(forKey: Key.frameCounter) ?? true
        #if PERSONAL_BUILD
        showsDebugDrawer = store.bool(forKey: Key.debugDrawer) ?? true
        keepsBIOSPutchar = store.bool(forKey: Key.keepBIOSPutchar) ?? true
        chosenTraceFolder = keptTraceFolder()
        #endif
    }

    #if PERSONAL_BUILD
    /// The settings kept in `store`, as `init(store:onThemeChange:)` reads them, with Settings ›
    /// Personal's trace folder (personal builds only): `defaultTraceFolder`, the app's own Traces folder,
    /// until the person chooses another, written from `home` as "~", each one chosen handed to
    /// `onTraceFolderChange`, and made, when Show in Finder needs it there, by `makeTraceFolder`. Nothing
    /// here locates or makes a folder: the app hands in its own, and the file system's way to make one.
    public convenience init(
        store: any SettingsStore, defaultTraceFolder: URL, home: String?,
        makeTraceFolder: @escaping @MainActor (URL) throws -> Void,
        onThemeChange: @escaping @MainActor (Theme) -> Void = { _ in },
        onTraceFolderChange: @escaping @MainActor (URL) -> Void = { _ in }
    ) {
        self.init(store: store, onThemeChange: onThemeChange)
        self.defaultTraceFolder = defaultTraceFolder
        self.home = home
        self.makeTraceFolder = makeTraceFolder
        self.onTraceFolderChange = onTraceFolderChange
    }
    #endif

    // MARK: What the window lists

    /// The window's tabs, in order: this build's.
    public var tabs: [SettingsTab] { SettingsTab.allCases }
    /// The theme's choices, Match the system first.
    public var themes: [Theme] { Theme.allCases }
    /// The text size's choices, smallest first.
    public var textSizes: [TextSize] { TextSize.allCases }
    /// The scale's choices, Fit the window first.
    public var pictureScales: [PictureScale] { PictureScale.allCases }
    /// The shape's choices, TV shape (4:3) first.
    public var pictureShapes: [PictureShape] { PictureShape.allCases }

    // MARK: Intents

    /// Chooses `theme`, keeps it, and tells the app when it changed.
    public func choose(_ theme: Theme) {
        store.set(theme.rawValue, forKey: Key.theme)
        guard theme != self.theme else { return }
        self.theme = theme
        onThemeChange(theme)
    }

    /// Chooses `textSize` and keeps it.
    public func choose(_ textSize: TextSize) {
        store.set(textSize.rawValue, forKey: Key.textSize)
        self.textSize = textSize
    }

    /// Chooses how the player scales the picture, and keeps it.
    public func choose(_ scale: PictureScale) {
        store.set(scale.rawValue, forKey: Key.pictureScale)
        pictureScale = scale
    }

    /// Chooses the picture's shape, and keeps it.
    public func choose(_ shape: PictureShape) {
        store.set(shape.rawValue, forKey: Key.pictureShape)
        pictureShape = shape
    }

    /// Turns smoothing the picture on or off, and keeps it.
    public func smoothPicture(_ smooths: Bool) {
        store.set(smooths, forKey: Key.smoothing)
        smoothsPicture = smooths
    }

    /// Turns the HUD's frame counter on or off, and keeps it.
    public func showFrameCounter(_ shows: Bool) {
        store.set(shows, forKey: Key.frameCounter)
        showsFrameCounter = shows
    }

    /// Shows `tab`, and remembers it for next time.
    public func show(_ tab: SettingsTab) {
        store.set(tab.rawValue, forKey: Key.tab)
        self.tab = tab
    }

    #if PERSONAL_BUILD
    /// Turns the debug drawer's option on or off, and keeps it.
    public func showDebugDrawer(_ shows: Bool) {
        store.set(shows, forKey: Key.debugDrawer)
        showsDebugDrawer = shows
    }

    /// Turns keeping the BIOS's putchar output on or off, and keeps it.
    public func keepBIOSPutchar(_ keeps: Bool) {
        store.set(keeps, forKey: Key.keepBIOSPutchar)
        keepsBIOSPutchar = keeps
    }

    /// Opens the file picker for the trace folder: Choose….
    public func chooseTraceFolder() {
        isChoosingTraceFolder = true
    }

    /// Makes `folder`, which the file picker gave, the trace folder: kept by its bookmark — a plain one,
    /// since the personal build that has this tab is unsandboxed — and handed on to the recorder. A folder
    /// whose bookmark can't be made is used until the app quits, and the one kept before stays kept.
    public func useTraceFolder(_ folder: URL) {
        isChoosingTraceFolder = false
        if let bookmark = try? folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            store.set(bookmark.base64EncodedString(), forKey: Key.traceFolder)
        }
        chosenTraceFolder = folder
        onTraceFolderChange(folder)
    }

    /// The trace folder, for Show in Finder: made first, through the `makeTraceFolder` the app hands in,
    /// if it isn't there yet — the app's own Traces folder is made by the first recording otherwise — and
    /// nil when there is none, or it can't be made.
    public func traceFolderToShow() -> URL? {
        guard let folder = traceFolder else { return nil }
        guard (try? makeTraceFolder(folder)) != nil else { return nil }
        return folder
    }

    /// The trace folder as the design writes a folder: from "~" inside the home folder; empty for none.
    public var traceFolderShown: String {
        traceFolder.map { Folders.shown($0.standardized.path, home: home) } ?? ""
    }

    /// The folder the kept bookmark leads to; nil for none, for a stored value that isn't a bookmark, and
    /// for one that leads nowhere now, which all read as the default, the app's own folder. A bookmark the
    /// system calls stale is made again where its folder is now, and kept.
    private func keptTraceFolder() -> URL? {
        guard let kept = store.string(forKey: Key.traceFolder), let bookmark = Data(base64Encoded: kept) else { return nil }
        var isStale = false
        // Without mounting, as `KeptFile` resolves its bookmarks: a folder on a disc or server that isn't
        // there reads as the default, never a volume mounted at launch.
        guard let folder = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &isStale) else {
            return nil
        }
        if isStale, let again = try? folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            store.set(again.base64EncodedString(), forKey: Key.traceFolder)
        }
        return folder
    }
    #endif

    // MARK: Keys

    /// The keys each setting is kept under; `UserDefaultsSettingsStore` prefixes them with the app's name.
    enum Key {
        /// The theme: `Theme`'s raw value.
        static let theme = "theme"
        /// The text size: `TextSize`'s raw value.
        static let textSize = "textSize"
        /// The last tab shown: `SettingsTab`'s raw value.
        static let tab = "settingsTab"
        /// The picture's scale: `PictureScale`'s raw value.
        static let pictureScale = "pictureScale"
        /// The picture's shape: `PictureShape`'s raw value.
        static let pictureShape = "pictureShape"
        /// Smoothing the picture, a flag.
        static let smoothing = "smoothing"
        /// The HUD's frame counter, a flag.
        static let frameCounter = "frameCounter"
        #if PERSONAL_BUILD
        /// The debug drawer's option, a flag.
        static let debugDrawer = "debugDrawer"
        /// Keeping the BIOS's putchar output, a flag.
        static let keepBIOSPutchar = "keepBIOSPutchar"
        /// The trace folder chosen through the file picker: its bookmark's bytes, base64, as a string,
        /// so the store needs no kind of value beyond its strings and flags.
        static let traceFolder = "traceFolder"
        #endif
    }
}
