// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import Metal
@testable import PresentationPlayer
import Testing

/// The halfword VRAM holds for a 15-bit colour, each channel 0–31, with the mask bit if `mask`.
private func halfword(_ red: UInt16, _ green: UInt16, _ blue: UInt16, mask: Bool = false) -> UInt16 {
    red | green << 5 | blue << 10 | (mask ? 0x8000 : 0)
}

/// A 15-bit picture of `pixels`, `width` to a row, little-endian as the console cuts it, cut at `frame`.
private func fifteenBit(_ width: Int, _ pixels: [UInt16], frame: Int = 1) throws -> FramePicture {
    let bytes = pixels.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }
    return FramePicture(try #require(PS1Picture(width: width, height: pixels.count / width, depth: .fifteenBit, bytes: bytes, frame: frame)))
}

/// A 24-bit picture of `bytes`, red, green and blue a pixel, `width` pixels to a row, cut at `frame`.
private func twentyFourBit(_ width: Int, _ bytes: [UInt8], frame: Int = 1) throws -> FramePicture {
    FramePicture(try #require(PS1Picture(width: width, height: bytes.count / (width * 3), depth: .twentyFourBit, bytes: bytes, frame: frame)))
}

/// Whether each channel of `pixel` is within 2 of `expected`'s: a blend's rounding.
private func near(_ pixel: [UInt8], _ expected: [UInt8]) -> Bool {
    pixel.count == expected.count && zip(pixel, expected).allSatisfy { abs(Int($0) - Int($1)) <= 2 }
}

/// What the renderer drew into a texture, read back.
private struct Drawn {
    let width: Int
    let height: Int
    /// Red, green, blue and alpha a pixel, row by row from the top.
    let bytes: [UInt8]

    /// The pixel in column `x` of row `y`, as red, green, blue and alpha.
    func pixel(_ x: Int, _ y: Int) -> [UInt8] {
        let start = (y * width + x) * 4
        return Array(bytes[start..<start + 4])
    }
}

/// With no Metal device there's nothing to draw with: the renderer isn't made, and `FrameView` stays
/// empty rather than trapping.
@MainActor
@Test func withNoMetalDeviceThereIsNoRenderer() {
    #expect(FrameRenderer(device: nil) == nil)
}

/// The renderer drawing known pictures into a texture of the test's own, read back pixel by pixel at
/// twice the picture's size, so each pixel's centre lies well inside the picture's pixel it shows. Metal
/// needs a GPU, which CI's virtual machines don't have: there the suite is skipped.
@MainActor
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil, "needs a Metal device, which CI's virtual machines don't have"))
struct FrameRendererTests {
    let device: any MTLDevice
    let renderer: FrameRenderer

    init() throws {
        device = try #require(MTLCreateSystemDefaultDevice())
        renderer = try #require(FrameRenderer(device: device, pixelFormat: .rgba8Unorm), "the shader compiles and its pipeline builds")
    }

    /// What the renderer draws into a new `width` × `height` texture.
    private func drawn(width: Int, height: Int) throws -> Drawn {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .managed
        let target = try #require(device.makeTexture(descriptor: descriptor))
        let commands = try #require(renderer.draw(into: target))
        commands.waitUntilCompleted()
        #expect(commands.status == .completed)
        #expect(commands.error == nil)

        // A managed texture is copied back to the CPU's side before it is read.
        let queue = try #require(device.makeCommandQueue())
        let readBack = try #require(queue.makeCommandBuffer())
        let blit = try #require(readBack.makeBlitCommandEncoder())
        blit.synchronize(resource: target)
        blit.endEncoding()
        readBack.commit()
        readBack.waitUntilCompleted()

        var bytes = [UInt8](repeating: 0xAA, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            target.getBytes(buffer.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return Drawn(width: target.width, height: target.height, bytes: bytes)
    }

    @Test func fifteenBitColoursAreWidenedToEightBitsAndTheMaskBitIgnored() throws {
        let picture = try fifteenBit(4, [
            halfword(31, 0, 0), halfword(0, 31, 0), halfword(0, 0, 31), halfword(31, 31, 31, mask: true),
            halfword(16, 8, 1), halfword(0, 0, 0, mask: true), halfword(1, 2, 3), halfword(30, 15, 0),
        ])
        #expect(renderer.show(picture, smoothing: false))
        let drawn = try drawn(width: 8, height: 4)
        #expect(drawn.width == 8 && drawn.height == 4)
        // Each field c as (c << 3) | (c >> 2): 31 → 255, 30 → 247, 16 → 132, 15 → 123, 8 → 66, 3 → 24,
        // 2 → 16, 1 → 8; alpha always 255.
        let colours: [[UInt8]] = [
            [255, 0, 0, 255], [0, 255, 0, 255], [0, 0, 255, 255], [255, 255, 255, 255],
            [132, 66, 8, 255], [0, 0, 0, 255], [8, 16, 24, 255], [247, 123, 0, 255],
        ]
        for (index, colour) in colours.enumerated() {
            let x = index % 4 * 2, y = index / 4 * 2
            for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
                #expect(drawn.pixel(x + dx, y + dy) == colour, "picture pixel \(index), drawn at (\(x + dx), \(y + dy))")
            }
        }
    }

    @Test func twentyFourBitPixelsAreThreeBytesEach() throws {
        let picture = try twentyFourBit(2, [
            255, 0, 0, 0, 128, 255,
            1, 2, 3, 200, 100, 50,
        ])
        #expect(renderer.show(picture, smoothing: false))
        let drawn = try drawn(width: 4, height: 4)
        #expect(drawn.width == 4 && drawn.height == 4)
        let colours: [[UInt8]] = [[255, 0, 0, 255], [0, 128, 255, 255], [1, 2, 3, 255], [200, 100, 50, 255]]
        for (index, colour) in colours.enumerated() {
            let x = index % 2 * 2, y = index / 2 * 2
            for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
                #expect(drawn.pixel(x + dx, y + dy) == colour, "picture pixel \(index), drawn at (\(x + dx), \(y + dy))")
            }
        }
    }

    @Test func smoothingBlendsAnEdgeThatNearestNeighbourKeepsSharp() throws {
        let picture = try fifteenBit(2, [halfword(0, 0, 0), halfword(31, 31, 31)])
        renderer.show(picture, smoothing: false)
        let nearest = try drawn(width: 4, height: 2)
        #expect(nearest.pixel(1, 0) == [0, 0, 0, 255], "nearest-neighbour: black up to the edge")
        #expect(nearest.pixel(2, 0) == [255, 255, 255, 255], "and white from it")

        #expect(renderer.show(picture, smoothing: true), "turning smoothing on draws again")
        let smooth = try drawn(width: 4, height: 2)
        // Pixel 1's centre is a quarter of the way from black's centre to white's, pixel 2's three quarters.
        let beside = smooth.pixel(1, 0), past = smooth.pixel(2, 0)
        #expect(beside != nearest.pixel(1, 0), "smoothing changes the pixel beside the edge")
        #expect((62...66).contains(beside[0]) && beside[0] == beside[1] && beside[1] == beside[2], "a quarter of white: \(beside)")
        #expect((189...193).contains(past[0]) && past[0] == past[1] && past[1] == past[2], "three quarters: \(past)")
        #expect(beside[3] == 255 && past[3] == 255)
        #expect(smooth.pixel(0, 0) == [0, 0, 0, 255], "past the picture's edge its edge pixel holds")
        #expect(smooth.pixel(3, 1) == [255, 255, 255, 255])
    }

    @Test func smoothingBlendsTwentyFourBitPixelsChannelByChannel() throws {
        let picture = try twentyFourBit(2, [200, 0, 40, 0, 100, 240])
        renderer.show(picture, smoothing: false)
        let nearest = try drawn(width: 4, height: 2)
        #expect(nearest.pixel(1, 0) == [200, 0, 40, 255], "nearest-neighbour: the left pixel up to the edge")
        #expect(nearest.pixel(2, 0) == [0, 100, 240, 255], "and the right from it")

        #expect(renderer.show(picture, smoothing: true), "turning smoothing on draws again")
        let smooth = try drawn(width: 4, height: 2)
        // Pixel 1's centre is a quarter of the way from the left pixel's centre to the right's, pixel 2's
        // three quarters: each of the three bytes blended on its own, 0.75 × left + 0.25 × right.
        #expect(near(smooth.pixel(1, 0), [150, 25, 90, 255]), "a quarter of the way: \(smooth.pixel(1, 0))")
        #expect(near(smooth.pixel(2, 0), [50, 75, 190, 255]), "three quarters: \(smooth.pixel(2, 0))")
        #expect(smooth.pixel(0, 0) == [200, 0, 40, 255], "past the picture's edge its edge pixel holds")
        #expect(smooth.pixel(3, 1) == [0, 100, 240, 255])
    }

    @Test func noPictureDrawsNothingSoTheBackgroundShows() throws {
        renderer.show(try fifteenBit(1, [halfword(31, 0, 0)]), smoothing: false)
        #expect(try drawn(width: 2, height: 2).pixel(0, 0) == [255, 0, 0, 255])
        #expect(renderer.show(nil, smoothing: false), "taking the picture away draws again")
        let drawn = try drawn(width: 2, height: 2)
        #expect(drawn.bytes.allSatisfy { $0 == 0 }, "cleared to transparent: \(drawn.bytes)")
    }

    @Test func onlyTheLatestPictureIsDrawnIntoTwoTexturesInTurnMadeAgainOnlyForANewSizeOrDepth() throws {
        let red = try fifteenBit(2, [halfword(31, 0, 0), halfword(31, 0, 0)], frame: 1)
        let green = try fifteenBit(2, [halfword(0, 31, 0), halfword(0, 31, 0)], frame: 2)
        let blue = try fifteenBit(2, [halfword(0, 0, 31), halfword(0, 0, 31)], frame: 3)
        #expect(renderer.show(red, smoothing: false))
        #expect(!renderer.show(red, smoothing: false), "the same picture again draws nothing new")
        let sameFrame = try fifteenBit(2, [halfword(0, 0, 31), halfword(0, 0, 31)], frame: 1)
        #expect(!renderer.show(sameFrame, smoothing: false), "a picture is known by its frame: one cut at the same frame is the same picture")
        #expect(renderer.show(green, smoothing: false))
        #expect(try drawn(width: 2, height: 1).pixel(0, 0) == [0, 255, 0, 255], "the latest picture, the one before never drawn")
        // Each texture held here, so a new one can't take a released one's place unseen.
        let first = try #require(renderer.texture)
        #expect(renderer.textures.count == 2)

        renderer.show(blue, smoothing: false)
        #expect(try drawn(width: 2, height: 1).pixel(1, 0) == [0, 0, 255, 255])
        let second = try #require(renderer.texture)
        #expect(second !== first, "the next picture goes into the other texture, not the one the last draw read")
        #expect(renderer.textures.count == 2 && renderer.textures.contains { $0 === first }, "the same size and depth: both kept")

        renderer.show(try fifteenBit(2, [halfword(31, 0, 0), halfword(31, 0, 0)], frame: 4), smoothing: false)
        #expect(try drawn(width: 2, height: 1).pixel(0, 0) == [255, 0, 0, 255])
        #expect(renderer.texture === first, "and the one after into the first again")

        renderer.show(try fifteenBit(4, [halfword(31, 0, 0), halfword(31, 0, 0), halfword(31, 0, 0), halfword(31, 0, 0)], frame: 5), smoothing: false)
        #expect(try drawn(width: 4, height: 1).pixel(3, 0) == [255, 0, 0, 255])
        let wider = try #require(renderer.texture)
        #expect(wider !== first && wider !== second, "a new width: new textures")
        #expect(!renderer.textures.contains { $0 === first || $0 === second })

        renderer.show(try twentyFourBit(4, [UInt8](repeating: 255, count: 12), frame: 6), smoothing: false)
        #expect(try drawn(width: 4, height: 1).pixel(0, 0) == [255, 255, 255, 255])
        let texture = try #require(renderer.texture)
        #expect(texture !== wider, "a new depth: new textures")
        #expect(texture.pixelFormat == .r8Uint && texture.width == 12 && texture.height == 1, "24 bits: three bytes a pixel")
    }

    /// The shader is compiled, and the queue made, once a GPU, not once a view: every renderer on it
    /// shares them, and each colour format's pipeline.
    @Test func renderersOnOneGPUShareItsQueueAndEachFormatsPipeline() throws {
        let another = try #require(FrameRenderer(device: device, pixelFormat: .rgba8Unorm))
        #expect(another.queue === renderer.queue, "one queue a GPU")
        #expect(another.pipeline === renderer.pipeline, "one pipeline a format")
        let onAView = try #require(FrameRenderer(device: device))
        #expect(onAView.queue === renderer.queue)
        #expect(onAView.pipeline !== renderer.pipeline, "another format: a pipeline of its own, over the same compiled shader")
        #expect(onAView.pixelFormat == .bgra8Unorm)
    }
}
