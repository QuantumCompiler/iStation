// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import MetalKit
import PresentationStyles
import SwiftUI

/// The console's picture, drawn by Metal: an `MTKView` that draws once for each new picture — the latest
/// one, never a queue of them — nearest-neighbour, or bilinear while `smoothing` is on. It fills the
/// frame it is given, the picture stretched to it: placing and scaling it as the Video settings say is
/// 5g's, over `PictureGeometry`. With no picture, or with no Metal device to draw with, it draws nothing,
/// and whatever is behind it shows.
public struct FrameView: View {
    private let picture: FramePicture?
    private let smoothing: Bool

    /// The view drawing `picture`, smoothed while `smoothing` is on; nil draws nothing.
    public init(picture: FramePicture?, smoothing: Bool) {
        self.picture = picture
        self.smoothing = smoothing
    }

    public var body: some View {
        FrameSurface(picture: picture, smoothing: smoothing)
    }
}

/// The `MTKView` itself, with its `FrameRenderer` as its coordinator: nil when there's no Metal device,
/// or Metal can't build the pipeline, and then the view stays empty.
private struct FrameSurface {
    let picture: FramePicture?
    let smoothing: Bool

    /// A paused view that draws only when asked — a new picture, a new size — and clears to transparent,
    /// so whatever is behind it shows wherever it draws no picture.
    @MainActor
    func makeView(_ renderer: FrameRenderer?) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer?.device)
        if let renderer { view.colorPixelFormat = renderer.pixelFormat }
        view.clearColor = MTLClearColor()
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        view.delegate = renderer
        #if os(macOS)
        view.layer?.isOpaque = false
        // The console's colours are sRGB's, as iOS takes every drawable's to be: matched to the display,
        // rather than handed to it as they are, which would oversaturate them on a wide-gamut screen.
        view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        #else
        view.isOpaque = false
        view.backgroundColor = nil
        #endif
        update(view, renderer)
        return view
    }

    /// Hands the renderer the picture and asks the view to draw again when that changes what it draws.
    @MainActor
    func update(_ view: MTKView, _ renderer: FrameRenderer?) {
        if renderer?.show(picture, smoothing: smoothing) == true { view.drawAgain() }
    }
}

#if os(macOS)
extension FrameSurface: NSViewRepresentable {
    func makeCoordinator() -> FrameRenderer? {
        FrameRenderer(device: MTLCreateSystemDefaultDevice())
    }

    func makeNSView(context: Context) -> MTKView {
        makeView(context.coordinator)
    }

    func updateNSView(_ view: MTKView, context: Context) {
        update(view, context.coordinator)
    }
}
#elseif os(iOS)
extension FrameSurface: UIViewRepresentable {
    func makeCoordinator() -> FrameRenderer? {
        FrameRenderer(device: MTLCreateSystemDefaultDevice())
    }

    func makeUIView(context: Context) -> MTKView {
        makeView(context.coordinator)
    }

    func updateUIView(_ view: MTKView, context: Context) {
        update(view, context.coordinator)
    }
}
#endif

#if DEBUG
extension View {
    /// The preview at the smallest the picture is drawn on this platform, over the player's screen.
    fileprivate func onPlayerScreen() -> some View {
        frame(width: Metrics.layout.pictureMinWidth, height: Metrics.layout.pictureMinHeight)
            .background(Palette.screen)
    }
}

#Preview("15-bit test pattern") {
    FrameView(picture: PreviewPictures.fifteenBit, smoothing: false)
        .onPlayerScreen()
}

#Preview("24-bit test pattern") {
    FrameView(picture: PreviewPictures.twentyFourBit, smoothing: false)
        .onPlayerScreen()
}

#Preview("Smoothing on") {
    FrameView(picture: PreviewPictures.fifteenBit, smoothing: true)
        .onPlayerScreen()
}

#Preview("No picture") {
    FrameView(picture: nil, smoothing: false)
        .onPlayerScreen()
}
#endif
