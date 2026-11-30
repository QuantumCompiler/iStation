// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Metal
import MetalKit

/// Draws the console's picture with Metal: for `FrameView`'s `MTKView`, or, in the tests, into a texture
/// of their own. The shader, its pipeline and the command queue are made once per GPU and shared by
/// every renderer drawing on it (`FrameDevice`). Each new picture's rows go into a texture as the console
/// cut them — 15-bit halfwords into an `.r16Uint` texture, one texel a pixel; 24-bit bytes into an
/// `.r8Uint` texture three times as wide — and the fragment shader turns them into colour, so the copy
/// is all a frame costs the CPU (the decision of 2026-11-22). Only the latest picture is kept: one
/// handed in after another that hasn't been drawn yet replaces it, and is drawn alone.
@MainActor
final class FrameRenderer: NSObject, MTKViewDelegate {
    /// The GPU it draws with.
    let device: any MTLDevice
    /// The colour format it draws in: the view's, or the test's texture's.
    let pixelFormat: MTLPixelFormat
    /// The picture drawn next, the latest handed in; nil draws nothing.
    private(set) var picture: FramePicture?
    /// Whether the picture is drawn smoothed, bilinear, rather than nearest-neighbour.
    private(set) var smoothing = false
    /// The two textures the pictures' rows go into in turn, so a new picture is never written into the
    /// texture the last frame's commands may still be reading; both made again only when the size or
    /// depth changes. Empty until the first picture is drawn.
    private(set) var textures: [any MTLTexture] = []
    /// The texture holding the latest picture's rows, the one the next draw reads; nil until one is.
    var texture: (any MTLTexture)? { textures.isEmpty ? nil : textures[current] }

    /// The GPU's queue, shared with every renderer on it.
    let queue: any MTLCommandQueue
    /// The pipeline for `pixelFormat`, shared with every renderer on the GPU drawing in it.
    let pipeline: any MTLRenderPipelineState
    /// Which of `textures` holds the latest picture.
    private var current = 0
    /// The last commands that read each of `textures`, which may still be running.
    private var readers: [(any MTLCommandBuffer)?] = [nil, nil]
    /// Whether `texture` holds `picture`'s rows yet: they are copied in when it is next drawn, so a
    /// picture replaced before then is never copied at all.
    private var isUploaded = false
    /// The pass a texture of the caller's is drawn with, made once.
    private let offscreenPass = MTLRenderPassDescriptor()

    /// A renderer drawing with `device` in `pixelFormat`. Nil without a device — a Mac with no GPU, as
    /// CI's virtual machines are — or when Metal can't build its pipeline: then there is nothing to draw
    /// with, and the view stays empty rather than trapping.
    init?(device: (any MTLDevice)?, pixelFormat: MTLPixelFormat = .bgra8Unorm) {
        guard let device, let made = FrameDevice.made(on: device, pixelFormat: pixelFormat) else { return nil }
        self.device = device
        self.pixelFormat = pixelFormat
        queue = made.queue
        pipeline = made.pipeline
        super.init()
        let attachment = offscreenPass.colorAttachments[0]
        attachment?.loadAction = .clear
        attachment?.clearColor = MTLClearColor()
        attachment?.storeAction = .store
    }

    /// Takes `picture` to draw next, smoothed or not, in place of whatever it held. True when that
    /// changes what it draws, so its view must draw again. A picture is known by the frame it was cut
    /// at, so one whose frame is the held one's changes nothing: a number compared, never the bytes.
    @discardableResult
    func show(_ picture: FramePicture?, smoothing: Bool) -> Bool {
        let isNewPicture = picture?.frame != self.picture?.frame
        guard isNewPicture || smoothing != self.smoothing else { return false }
        if isNewPicture {
            self.picture = picture
            isUploaded = false
        }
        self.smoothing = smoothing
        return true
    }

    /// Draws into `target`, a texture in `pixelFormat` that can be rendered to, as a view's drawable is
    /// drawn: the tests' way to read the picture back without a window. The commands it committed, nil
    /// if Metal couldn't make them.
    @discardableResult
    func draw(into target: any MTLTexture) -> (any MTLCommandBuffer)? {
        offscreenPass.colorAttachments[0].texture = target
        return encode(offscreenPass, presenting: nil)
    }

    // MARK: - MTKViewDelegate

    /// A new size draws the picture again, stretched to it.
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        view.drawAgain()
    }

    /// Draws the latest picture into the view's next drawable, cleared to transparent around it.
    func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return }
        encode(pass, presenting: drawable)
    }

    // MARK: - Drawing

    /// Clears `pass`'s texture to transparent and, with a picture, draws it over the whole of it; then
    /// presents `drawable`, if there is one, and commits.
    @discardableResult
    private func encode(_ pass: MTLRenderPassDescriptor, presenting drawable: (any MTLDrawable)?) -> (any MTLCommandBuffer)? {
        let rows = picture.flatMap { upload($0) }
        guard let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass)
        else { return nil }
        if let rows, let picture {
            var uniforms = FrameUniforms(twentyFourBit: picture.isTwentyFourBit ? 1 : 0, smoothing: smoothing ? 1 : 0)
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(rows, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            readers[current] = commands
        }
        encoder.endEncoding()
        if let drawable { commands.present(drawable) }
        commands.commit()
        return commands
    }

    /// The texture holding `picture`'s rows, copying them in unless it already holds them: into the
    /// texture the last draw didn't read, so nothing waits for it. Both textures are made again only
    /// when the picture's size or depth changes; nil if Metal can't make them.
    private func upload(_ picture: FramePicture) -> (any MTLTexture)? {
        if isUploaded, let texture { return texture }
        let geometry = picture.geometry
        let format: MTLPixelFormat = picture.isTwentyFourBit ? .r8Uint : .r16Uint
        let columns = picture.isTwentyFourBit ? geometry.width * 3 : geometry.width
        let next: Int
        if let made = textures.first, made.pixelFormat == format, made.width == columns, made.height == geometry.height {
            next = 1 - current
            // The draw before last read this one: long finished at a frame a vertical blank, for one quad.
            // Should it not have, writing under it would tear the picture, so it is waited for — the only
            // wait, and in practice never taken.
            if let reader = readers[next], reader.status != .completed, reader.status != .error {
                reader.waitUntilCompleted()
            }
        } else {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: columns, height: geometry.height, mipmapped: false
            )
            descriptor.usage = .shaderRead
            guard let first = device.makeTexture(descriptor: descriptor), let second = device.makeTexture(descriptor: descriptor) else {
                return nil
            }
            // Commands still reading the old ones hold them until they finish.
            textures = [first, second]
            readers = [nil, nil]
            next = 0
        }
        let texture = textures[next]
        picture.withUnsafeBytes { bytes in
            guard let rows = bytes.baseAddress else { return }
            texture.replace(
                region: MTLRegionMake2D(0, 0, columns, geometry.height), mipmapLevel: 0,
                withBytes: rows, bytesPerRow: picture.bytesPerRow
            )
        }
        current = next
        isUploaded = true
        return texture
    }

    /// The shader, compiled once a GPU by `FrameDevice`. The vertex stage covers the target with one
    /// quad, the picture's top-left corner at its top-left; the fragment stage reads the rows by integer
    /// and turns them into colour, as no sampler can read an integer texture:
    /// - 15 bits: red in bits 0–4, green 5–9 and blue 10–14, each widened to 8 bits as `(c << 3) | (c >> 2)`,
    ///   so 0 stays 0 and 31 becomes 255; the mask bit, 15, is no part of the colour, and alpha is 1.
    /// - 24 bits: three bytes a pixel, red, green and blue.
    /// - Nearest-neighbour by default; smoothing reads the four pixels around the point and blends them,
    ///   bilinear in the one pass, each edge pixel held past the picture's edge.
    static let shader = """
        #include <metal_stdlib>
        using namespace metal;

        struct FrameVaryings {
            float4 position [[position]];
            float2 uv;
        };

        struct FrameUniforms {
            uint twentyFourBit;
            uint smoothing;
        };

        vertex FrameVaryings frameVertex(uint id [[vertex_id]]) {
            float2 corner = float2(float(id & 1u), float(id >> 1u));
            FrameVaryings out;
            out.position = float4(corner.x * 2.0 - 1.0, 1.0 - corner.y * 2.0, 0.0, 1.0);
            out.uv = corner;
            return out;
        }

        float3 framePixel(texture2d<uint, access::read> rows, uint2 p, bool twentyFourBit) {
            uint3 c;
            if (twentyFourBit) {
                uint x = p.x * 3u;
                c = uint3(rows.read(uint2(x, p.y)).r, rows.read(uint2(x + 1u, p.y)).r, rows.read(uint2(x + 2u, p.y)).r);
            } else {
                uint v = rows.read(p).r;
                c = uint3(v, v >> 5u, v >> 10u) & 31u;
                c = (c << 3u) | (c >> 2u);
            }
            return float3(c) / 255.0;
        }

        fragment float4 frameFragment(FrameVaryings varyings [[stage_in]],
                                      texture2d<uint, access::read> rows [[texture(0)]],
                                      constant FrameUniforms &uniforms [[buffer(0)]]) {
            bool twentyFourBit = uniforms.twentyFourBit != 0u;
            uint2 size = uint2(twentyFourBit ? rows.get_width() / 3u : rows.get_width(), rows.get_height());
            float2 point = varyings.uv * float2(size);
            if (uniforms.smoothing == 0u) {
                return float4(framePixel(rows, min(uint2(point), size - 1u), twentyFourBit), 1.0);
            }
            float2 texel = point - 0.5;
            float2 low = floor(texel);
            float2 f = texel - low;
            int2 last = int2(size) - 1;
            uint2 a = uint2(clamp(int2(low), int2(0), last));
            uint2 b = uint2(clamp(int2(low) + 1, int2(0), last));
            float3 top = mix(framePixel(rows, a, twentyFourBit), framePixel(rows, uint2(b.x, a.y), twentyFourBit), f.x);
            float3 bottom = mix(framePixel(rows, uint2(a.x, b.y), twentyFourBit), framePixel(rows, b, twentyFourBit), f.x);
            return float4(mix(top, bottom, f.y), 1.0);
        }
        """
}

/// What every `FrameRenderer` on one GPU shares, made the first time one is: the shader's compiled
/// library, a pipeline for each colour format drawn in, and one command queue — so a new `FrameView`
/// compiles nothing on the main thread. Kept by the GPU's `registryID` for as long as the app runs.
@MainActor
enum FrameDevice {
    /// One GPU's queue, library and pipelines.
    private struct Made {
        let queue: any MTLCommandQueue
        let library: any MTLLibrary
        /// By `MTLPixelFormat.rawValue`.
        var pipelines: [UInt: any MTLRenderPipelineState] = [:]
    }

    private static var made: [UInt64: Made] = [:]

    /// `device`'s queue and its pipeline for `pixelFormat`, made now unless they already are; nil when
    /// Metal can't make them, which is tried again the next time.
    static func made(on device: any MTLDevice, pixelFormat: MTLPixelFormat) -> (queue: any MTLCommandQueue, pipeline: any MTLRenderPipelineState)? {
        let key = device.registryID
        var entry: Made
        if let cached = made[key] {
            entry = cached
        } else {
            // The shader is compiled from source in the app's own code: GPU code made from what the app
            // was built with, not host code from outside it, so not loaded code (ADR 0022 §1); a `.metal`
            // file would need SwiftPM's resource bundles, which the package doesn't use.
            guard let queue = device.makeCommandQueue(),
                  let library = try? device.makeLibrary(source: FrameRenderer.shader, options: nil)
            else { return nil }
            entry = Made(queue: queue, library: library)
            made[key] = entry
        }
        if let pipeline = entry.pipelines[pixelFormat.rawValue] { return (entry.queue, pipeline) }
        guard let vertex = entry.library.makeFunction(name: "frameVertex"),
              let fragment = entry.library.makeFunction(name: "frameFragment")
        else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        entry.pipelines[pixelFormat.rawValue] = pipeline
        made[key] = entry
        return (entry.queue, pipeline)
    }
}

/// The shader's `FrameUniforms`: whether the rows are 24-bit, and whether to smooth, each a `uint`.
private struct FrameUniforms {
    var twentyFourBit: UInt32
    var smoothing: UInt32
}

extension MTKView {
    /// Asks for one draw on the run loop's next pass: a paused view with `enableSetNeedsDisplay`, as
    /// `FrameView`'s is, draws only when asked.
    func drawAgain() {
        #if os(macOS)
        needsDisplay = true
        #else
        setNeedsDisplay()
        #endif
    }
}
