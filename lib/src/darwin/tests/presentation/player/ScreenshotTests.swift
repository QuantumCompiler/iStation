// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessSession
import CoreGraphics
import Foundation
import ImageIO
@testable import PresentationPlayer
import PresentationStyles
import SupportSandbox
import Testing

/// The PNG at `url`, its pixels as RGBA, 8 bits a channel, drawn into an sRGB bitmap of its own size;
/// nil when it isn't a readable image.
private func pixels(of url: URL) -> (width: Int, height: Int, rgba: [UInt8])? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    var rgba = [UInt8](repeating: 0, count: image.width * image.height * 4)
    let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(
            data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return true
    }
    guard drawn else { return nil }
    // The skipped byte is the alpha the picture always has.
    for alpha in stride(from: 3, to: rgba.count, by: 4) { rgba[alpha] = 255 }
    return (image.width, image.height, rgba)
}

/// The files in `folder`, by name; none when it isn't there.
private func files(in folder: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
}

/// 2026-11-29 at 09:41:12 UTC.
private let moment = Date(timeIntervalSince1970: 1_795_945_272)

/// A 15-bit picture, 4 × 2, every pixel its own colour, the mask bit set on one.
private func fifteenBit(frame: Int = 1) throws -> PS1Picture {
    let pixels: [UInt16] = [0x001F, 0x03E0, 0x7C00, 0x7FFF, 0x0000, 0x8421, 0x2D6B, 0x56B5]
    return try #require(PS1Picture(width: 4, height: 2, depth: .fifteenBit, bytes: pixels.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] }, frame: frame))
}

/// A 24-bit picture, 3 × 2.
private func twentyFourBit() throws -> PS1Picture {
    try #require(PS1Picture(width: 3, height: 2, depth: .twentyFourBit, bytes: Array(0..<18).map { UInt8($0 * 14) }, frame: 2))
}

/// Save Screenshot, over a scripted session and a Screenshots folder inside a `Sandbox`: the picture on
/// screen written as a PNG whose pixels read back as `RGBAConversion` makes them, named as the design
/// names it, the toast saying where; and nothing written without a picture, a folder or a run.
@MainActor
@Suite struct ScreenshotTests {
    let sandbox: Sandbox
    let folder: URL

    init() throws {
        sandbox = try Sandbox()
        folder = sandbox.url("Data/Screenshots")
    }

    /// A player saving into the sandbox's folder, playing `program` with `picture` on screen.
    private func player(showing picture: PS1Picture?, state: ConsoleSessionSnapshot.State = .running) async -> PlayerViewModel {
        let session = FakeSession(ConsoleSessionSnapshot(state: state, frame: 7, picture: picture))
        let player = PlayerViewModel(session: session, screenshots: folder)
        player.now = { moment }
        player.started(PlayerRun(biosFileName: "bios.bin", biosSize: 524_288, program: PlayerRun.Program(name: "gpu-test", fileName: "gpu-test.exe")))
        _ = await eventually { player.state != .nothingLoaded }
        return player
    }

    @Test func aScreenshotIsThePictureOnScreenAsAPNG() async throws {
        let picture = try fifteenBit()
        let player = await player(showing: picture)
        #expect(player.canSaveScreenshot)
        #expect(!FileManager.default.fileExists(atPath: folder.path), "the folder is made on first use")
        player.saveScreenshot()
        await player.screenshotsWritten()
        let name = Screenshot.fileName("gpu-test", at: moment)
        #expect(files(in: folder) == [name])
        let read = try #require(pixels(of: folder.appendingPathComponent(name)), "the screenshot is a readable PNG")
        let expected = picture.bytes.withUnsafeBytes { RGBAConversion.rgba($0, width: 4, height: 2, bytesPerRow: 8, depth: .fifteenBit) }
        #expect(read.width == 4 && read.height == 2)
        #expect(read.rgba == expected, "its pixels are the picture's, through the shared converter")
        // Anchored by hand, apart from the converter: 15-bit 0x001F is full red, 0x7FFF white.
        #expect(Array(read.rgba[0..<4]) == [255, 0, 0, 255])
        #expect(Array(read.rgba[12..<16]) == [255, 255, 255, 255])
        #expect(player.screenshotToast?.file?.lastPathComponent == name)
        #expect(player.screenshotToast?.text == "Saved “\(name)” to iStation’s Screenshots folder.")
        #expect(player.screenshotToast?.showsInFinder == true)
    }

    @Test func aTwentyFourBitPictureIsWrittenAsItsBytes() async throws {
        let player = await player(showing: try twentyFourBit())
        player.saveScreenshot()
        await player.screenshotsWritten()
        let file = try #require(player.screenshotToast?.file)
        let read = try #require(pixels(of: file))
        #expect(read.width == 3 && read.height == 2)
        let channels = Array(0..<18).map { UInt8($0 * 14) }
        let expected = stride(from: 0, to: 18, by: 3).flatMap { channels[$0..<$0 + 3] + [255] }
        #expect(read.rgba == expected)
    }

    @Test func theDesignsFileName() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        #expect(Screenshot.fileName("Harbor Lights (USA)", at: moment, timeZone: utc) == "Harbor Lights (USA) 2026-11-29 at 09.41.12.png")
        #expect(Screenshot.fileName("BIOS", at: moment, timeZone: utc) == "BIOS 2026-11-29 at 09.41.12.png")
        #expect(Screenshot.fileName("a/b:c", at: moment, timeZone: utc) == "a-b-c 2026-11-29 at 09.41.12.png", "no folder or colon in a file's name")
    }

    @Test func twoInOneSecondReplaceNeither() async throws {
        let player = await player(showing: try fifteenBit())
        player.saveScreenshot()
        player.saveScreenshot()
        await player.screenshotsWritten()
        let name = Screenshot.fileName("gpu-test", at: moment)
        #expect(files(in: folder) == [String(name.dropLast(4)) + " 2.png", name])
    }

    @Test func nothingIsWrittenWithoutAPicture() async throws {
        let player = await player(showing: nil)
        #expect(player.isPlaying && !player.canSaveScreenshot, "off while there's no picture")
        player.saveScreenshot()
        await player.screenshotsWritten()
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(player.screenshotToast == nil)
    }

    @Test func nothingIsWrittenWithoutAFolderOrARun() async throws {
        // The app hands no folder: no Save Screenshot at all.
        let session = FakeSession(ConsoleSessionSnapshot(state: .running, frame: 7, picture: try fifteenBit()))
        let noFolder = PlayerViewModel(session: session)
        noFolder.started(PlayerRun(biosFileName: "bios.bin", biosSize: 524_288))
        #expect(await eventually { noFolder.picture != nil })
        #expect(!noFolder.offersScreenshots && !noFolder.canSaveScreenshot)
        // Stopped, the picture kept: the run is over, and the player no longer holds the window.
        let stopped = await player(showing: try fifteenBit(), state: .stopped)
        #expect(stopped.picture != nil && !stopped.canSaveScreenshot)
        stopped.saveScreenshot()
        await stopped.screenshotsWritten()
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func notWhileAQuestionIsOpen() async throws {
        let player = await player(showing: try fifteenBit())
        player.askToStop()
        #expect(!player.canSaveScreenshot)
        player.saveScreenshot()
        await player.screenshotsWritten()
        #expect(files(in: folder).isEmpty)
    }

    @Test func aFailureIsSaidInPlainWords() async throws {
        // A file where the folder should be: the folder can't be made.
        try sandbox.write("not a folder", to: "Data/Screenshots")
        let player = await player(showing: try fifteenBit())
        player.saveScreenshot()
        await player.screenshotsWritten()
        let toast = try #require(player.screenshotToast)
        #expect(toast.file == nil && !toast.showsInFinder)
        #expect(toast.text == "The screenshot couldn’t be saved. Check there’s room on the Mac, then try again.")
        #expect(throws: Screenshot.Failure.folderNotMade) {
            try Screenshot.write(FramePicture(try fifteenBit()), named: "gpu-test", at: moment, into: folder)
        }
    }

    @Test func aToastGoesOnlyByItself() async throws {
        let player = await player(showing: try fifteenBit())
        player.saveScreenshot()
        await player.screenshotsWritten()
        let first = try #require(player.screenshotToast)
        player.saveScreenshot()
        await player.screenshotsWritten()
        let second = try #require(player.screenshotToast)
        #expect(first != second)
        player.dismissScreenshotToast(first)
        #expect(player.screenshotToast == second, "the first toast's time running out leaves the later one")
        player.dismissScreenshotToast(second)
        #expect(player.screenshotToast == nil)
    }
}
