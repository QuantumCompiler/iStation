// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if os(macOS)
import AppKit
#endif
import PresentationStyles
import SwiftUI

/// The player's screen, as the design's `Mac-PlayerRunning` draws it: while a run plays, the console's
/// picture, placed and sized as Settings › Video says — or, until the console draws one, the "No
/// picture yet" panel counting its frames — under the HUD, with the paused overlay while paused; while
/// nothing plays, what's happening. Reset and Stop ask in a `DetailsAlert`. On
/// macOS the app adds the window's title and toolbar with `playerChrome(_:idleTitle:)`, and keeps
/// full screen with `playerFullScreen(_:)` at its window's root; `playerWindow(_:idleTitle:)` is the
/// two together, for a window the player has to itself.
public struct PlayerView: View {
    private let viewModel: PlayerViewModel

    /// The screen for `viewModel`.
    public init(viewModel: PlayerViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ZStack {
            Palette.screen
                .ignoresSafeArea()
            if viewModel.isPlaying {
                PlayingScreen(viewModel: viewModel)
            } else {
                IdleScreen(viewModel: viewModel)
            }
        }
        .foregroundStyle(Palette.onScreen)
        #if os(macOS)
        .frame(minWidth: Metrics.playerMinWidth, minHeight: Metrics.playerMinHeight)
        #endif
        .sheet(item: alert) { alert in
            DetailsAlert(alert.title, message: alert.message, details: alert.details, actions: [
                DetailsAlert.Action("Cancel", role: .cancel) { viewModel.cancel() },
                DetailsAlert.Action(alert.confirmTitle, role: .destructive) { viewModel.confirm() },
            ])
        }
    }

    /// The open question's alert; dismissing the sheet cancels it.
    private var alert: Binding<PlayerAlert?> {
        Binding(
            get: { viewModel.alert },
            set: { if $0 == nil { viewModel.cancel() } }
        )
    }
}

/// The screen while nothing plays: the console's name and what's happening.
private struct IdleScreen: View {
    let viewModel: PlayerViewModel

    var body: some View {
        VStack(spacing: Metrics.stackSpacing) {
            Image(systemName: viewModel.state == .stopped ? Symbols.stopped : Symbols.nothingToPlay)
                .font(Typography.screenSymbol)
                .accessibilityHidden(true)
            Text(viewModel.consoleName)
                .textStyle(.title2)
            Text(viewModel.message)
                .textStyle(.body)
        }
        .multilineTextAlignment(.center)
        .padding(Metrics.contentPadding)
    }
}

/// The screen while a run plays: the picture, with the paused overlay's scrim over it while paused, or,
/// with no picture yet, the "No picture yet" panel or the overlay in its place; and the HUD over all.
/// The design centers both the panel and the overlay's words; with no picture for the scrim to dim, the
/// panel would show through them, so the overlay stands in for it.
private struct PlayingScreen: View {
    let viewModel: PlayerViewModel

    var body: some View {
        ZStack(alignment: .bottom) {
            if viewModel.picture != nil {
                PictureOnScreen(viewModel: viewModel)
                if viewModel.showsPausedOverlay {
                    PausedOverlay(viewModel: viewModel)
                }
            } else if viewModel.showsPausedOverlay {
                PausedOverlay(viewModel: viewModel)
            } else {
                NoPictureYet(viewModel: viewModel)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            VStack(spacing: Metrics.space3) {
                if let toast = viewModel.screenshotToast {
                    ScreenshotToastView(viewModel: viewModel, toast: toast)
                }
                PlayerHUD(viewModel: viewModel)
            }
            .padding(.horizontal, Metrics.space4)
            .padding(.bottom, Metrics.space3)
        }
    }
}

/// Save Screenshot's toast, over the HUD: where the screenshot went and Show in Finder, or that it
/// couldn't be saved; gone after `ScreenshotToast.duration`.
private struct ScreenshotToastView: View {
    let viewModel: PlayerViewModel
    let toast: ScreenshotToast

    var body: some View {
        Group {
            #if os(macOS)
            if let file = toast.file {
                Toast(toast.text, buttonTitle: ScreenshotToast.showInFinder) {
                    // Show in Finder is a toolkit call, purely visual: here in the view, as the BIOS pane's is.
                    NSWorkspace.shared.activateFileViewerSelecting([file])
                }
            } else {
                Toast(toast.text)
            }
            #else
            Toast(toast.text)
            #endif
        }
        // A new toast is a new view, so VoiceOver announces each, not only the first.
        .id(toast.id)
        .task(id: toast.id) {
            try? await Task.sleep(for: ScreenshotToast.duration)
            if !Task.isCancelled { viewModel.dismissScreenshotToast(toast) }
        }
    }
}

/// The console's picture, drawn by `FrameView` where the view-model places it in the screen — its size
/// and shape as Settings › Video says — on the picture's own ground until the first frame is drawn.
private struct PictureOnScreen: View {
    let viewModel: PlayerViewModel

    var body: some View {
        GeometryReader { screen in
            if let frame = viewModel.pictureFrame(in: screen.size) {
                FrameView(picture: viewModel.picture, smoothing: viewModel.smoothing)
                    .background(Palette.picture)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .accessibilityElement()
                    .accessibilityLabel(viewModel.pictureLabel(shown: frame.size))
                    .accessibilityAddTraits(.isImage)
            }
        }
    }
}

/// Where the picture will stand until the console draws one: the frames it has run.
private struct NoPictureYet: View {
    let viewModel: PlayerViewModel

    var body: some View {
        VStack(spacing: Metrics.space3) {
            Text("No picture yet")
                .textStyle(.title2)
            Text(viewModel.message)
                .textStyle(.body)
                .foregroundStyle(Palette.onScreenSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(viewModel.frameText)
                .textStyle(.largeTitle, weight: .regular, monospaced: true)
            Text(viewModel.framesRunCaption)
                .textStyle(.caption)
                .foregroundStyle(Palette.onScreenSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(Metrics.contentPadding)
        .accessibilityElement(children: .combine)
    }
}

/// The scrim over a paused game, with Resume.
private struct PausedOverlay: View {
    let viewModel: PlayerViewModel

    var body: some View {
        ZStack {
            Palette.overlay
                .ignoresSafeArea()
            VStack(spacing: Metrics.space3) {
                Text("Paused")
                    .textStyle(.title2)
                    .accessibilityAddTraits(.isHeader)
                Button("Resume") { viewModel.resume() }
                    .buttonStyle(SheetButtonStyle(.primary))
                    .help(Shortcut.pauseOrResume.help("Resume"))
            }
        }
    }
}

#if DEBUG
extension View {
    /// The preview as the window's content shows it: the default window, below its toolbar.
    fileprivate func inWindow() -> some View {
        frame(width: Metrics.layout.windowWidth, height: Metrics.layout.windowHeight - Metrics.layout.toolbar)
    }
}

#Preview("Nothing loaded") {
    PlayerView(viewModel: PreviewPlayer.nothingLoaded())
        .inWindow()
}

#Preview("Running") {
    PlayerView(viewModel: PreviewPlayer.running())
        .inWindow()
}

#Preview("Running, the picture fitted") {
    PlayerView(viewModel: PreviewPlayer.picture())
        .inWindow()
}

#Preview("Running, the picture in whole multiples") {
    PlayerView(viewModel: PreviewPlayer.picture(PlayerVideo(scale: .wholeMultiples, shape: .television, smoothing: false, showsFrameCounter: true)))
        .inWindow()
}

#Preview("Running, the picture smoothed in square pixels, no frame counter") {
    PlayerView(viewModel: PreviewPlayer.picture(PlayerVideo(scale: .fit, shape: .squarePixels, smoothing: true, showsFrameCounter: false)))
        .inWindow()
}

#Preview("Running, a screenshot saved") {
    PlayerView(viewModel: PreviewPlayer.screenshotSaved())
        .inWindow()
}

#Preview("Running, a screenshot that couldn’t be saved") {
    PlayerView(viewModel: PreviewPlayer.screenshotSaved(failed: true))
        .inWindow()
}

#Preview("Paused over the picture") {
    PlayerView(viewModel: PreviewPlayer.picture(paused: true))
        .inWindow()
}

#Preview("Full screen, the picture") {
    PlayerView(viewModel: PreviewPlayer.picture(fullScreen: true))
        .frame(width: Metrics.layout.windowWidth, height: Metrics.layout.windowHeight)
}

#Preview("Minimum size, the picture") {
    PlayerView(viewModel: PreviewPlayer.picture())
        .frame(width: Metrics.layout.windowMinWidth, height: Metrics.layout.windowMinHeight - Metrics.layout.toolbar)
}

#Preview("Running, first second") {
    PlayerView(viewModel: PreviewPlayer.justStarted())
        .inWindow()
}

#Preview("Running a PS-EXE") {
    PlayerView(viewModel: PreviewPlayer.running(PreviewPlayer.program))
        .inWindow()
}

#Preview("Paused") {
    PlayerView(viewModel: PreviewPlayer.paused())
        .inWindow()
}

#Preview("Stopped") {
    PlayerView(viewModel: PreviewPlayer.stopped())
        .inWindow()
}

#Preview("Reset confirm") {
    PlayerView(viewModel: PreviewPlayer.resetConfirm())
        .inWindow()
}

#Preview("Reset confirm, PS-EXE") {
    PlayerView(viewModel: PreviewPlayer.resetConfirm(PreviewPlayer.program))
        .inWindow()
}

#Preview("Stop confirm") {
    PlayerView(viewModel: PreviewPlayer.stopConfirm())
        .inWindow()
}

#Preview("Stop confirm, PS-EXE") {
    PlayerView(viewModel: PreviewPlayer.stopConfirm(PreviewPlayer.program))
        .inWindow()
}

#Preview("Full screen") {
    PlayerView(viewModel: PreviewPlayer.fullScreen())
        .frame(width: Metrics.layout.windowWidth, height: Metrics.layout.windowHeight)
}

#Preview("Minimum size") {
    PlayerView(viewModel: PreviewPlayer.running())
        .frame(width: Metrics.layout.windowMinWidth, height: Metrics.layout.windowMinHeight - Metrics.layout.toolbar)
}
#endif
