// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import BusinessPS1
import BusinessSession
import CoreGraphics
import PresentationStyles
@testable import PresentationPlayer
import Testing

/// Where the player draws the picture for each scale and shape, at the default window (1280 × 800) and
/// the least (800 × 560), with 320 × 240 and 640 × 480 pictures, every value worked out by hand from the
/// design's prototype: on the Mac the screen less 24 points each side and 96 of height, lifted 30 points,
/// sizes rounded to whole points. The screen is the window less its 52-point toolbar, or the whole window
/// in full screen.
@Suite struct PictureLayoutTests {
    static let small = PictureGeometry(width: 320, height: 240)
    static let large = PictureGeometry(width: 640, height: 480)
    /// The default window's screen, below the toolbar: 1280 × (800 − 52).
    static let defaultScreen = CGSize(width: 1280, height: 748)
    /// The least window's screen, below the toolbar: 800 × (560 − 52).
    static let leastScreen = CGSize(width: 800, height: 508)

    @Test func theScreensAreTheWindowsBelowTheToolbar() {
        #expect(Self.defaultScreen == CGSize(width: Metrics.mac.windowWidth, height: Metrics.mac.windowHeight - Metrics.mac.toolbar))
        #expect(Self.leastScreen == CGSize(width: Metrics.mac.windowMinWidth, height: Metrics.mac.windowMinHeight - Metrics.mac.toolbar))
    }

    @Test func theAreaIsTheScreenLessTheInsetsLifted() {
        // 1280 − 48 by 748 − 96, its top at (748 − 60) ÷ 2 − 652 ÷ 2 = 18.
        #expect(PictureLayout.area(in: Self.defaultScreen) == CGRect(x: 24, y: 18, width: 1232, height: 652))
        // 800 − 48 by 508 − 96, its top at (508 − 60) ÷ 2 − 412 ÷ 2 = 18.
        #expect(PictureLayout.area(in: Self.leastScreen) == CGRect(x: 24, y: 18, width: 752, height: 412))
        // Full screen, 1280 × 800: 1232 by 704, its top at 370 − 352 = 18.
        #expect(PictureLayout.area(in: CGSize(width: 1280, height: 800)) == CGRect(x: 24, y: 18, width: 1232, height: 704))
    }

    // MARK: 1280 × 800

    @Test(arguments: [Self.small, Self.large], PictureShape.allCases)
    func fittedInTheDefaultWindow(picture: PictureGeometry, shape: PictureShape) {
        // 1232 wide would be 924 tall, over 652: 652 tall, 652 × 4 ÷ 3 = 869.33, 869 wide. Both pictures
        // are 4:3 with square pixels, so both shapes agree.
        let frame = PictureLayout.frame(of: picture, in: Self.defaultScreen, scale: .fit, shape: shape)
        #expect(frame.size == CGSize(width: 869, height: 652))
        #expect(frame.origin == CGPoint(x: 206, y: 18), "centred in the area, 640 − 434.5 = 205.5 rounded to a whole point")
    }

    @Test(arguments: PictureShape.allCases)
    func aSmallPictureInWholeMultiplesInTheDefaultWindow(shape: PictureShape) {
        // 1232 ÷ 320 = 3.85, 652 ÷ 240 = 2.72: twice, 640 × 480, its top at 18 + 326 − 240 = 104.
        let frame = PictureLayout.frame(of: Self.small, in: Self.defaultScreen, scale: .wholeMultiples, shape: shape)
        #expect(frame == CGRect(x: 320, y: 104, width: 640, height: 480))
    }

    @Test(arguments: PictureShape.allCases)
    func aLargePictureInWholeMultiplesInTheDefaultWindow(shape: PictureShape) {
        // 1232 ÷ 640 = 1.93, 652 ÷ 480 = 1.36: once, 640 × 480.
        let frame = PictureLayout.frame(of: Self.large, in: Self.defaultScreen, scale: .wholeMultiples, shape: shape)
        #expect(frame == CGRect(x: 320, y: 104, width: 640, height: 480))
    }

    // MARK: 800 × 560

    @Test(arguments: [Self.small, Self.large], PictureShape.allCases)
    func fittedInTheLeastWindow(picture: PictureGeometry, shape: PictureShape) {
        // 752 wide would be 564 tall, over 412: 412 tall, 412 × 4 ÷ 3 = 549.33, 549 wide.
        let frame = PictureLayout.frame(of: picture, in: Self.leastScreen, scale: .fit, shape: shape)
        #expect(frame.size == CGSize(width: 549, height: 412))
        #expect(frame.origin == CGPoint(x: 126, y: 18), "400 − 274.5 = 125.5, rounded")
    }

    @Test(arguments: PictureShape.allCases)
    func aSmallPictureInWholeMultiplesInTheLeastWindow(shape: PictureShape) {
        // 752 ÷ 320 = 2.35, 412 ÷ 240 = 1.72: once, 320 × 240, its top at 18 + 206 − 120 = 104.
        let frame = PictureLayout.frame(of: Self.small, in: Self.leastScreen, scale: .wholeMultiples, shape: shape)
        #expect(frame == CGRect(x: 240, y: 104, width: 320, height: 240))
    }

    @Test(arguments: PictureShape.allCases)
    func aLargePictureThatNoWholeMultipleFitsIsFitted(shape: PictureShape) {
        // 412 ÷ 480 = 0.86: not even once, so fitted, 549 × 412, rather than cut off.
        let frame = PictureLayout.frame(of: Self.large, in: Self.leastScreen, scale: .wholeMultiples, shape: shape)
        #expect(frame.size == CGSize(width: 549, height: 412))
    }

    // MARK: Full screen, and the shapes apart

    @Test func fullScreenGivesThePictureTheToolbarsHeight() {
        let screen = CGSize(width: 1280, height: 800)
        // 704 tall, 704 × 4 ÷ 3 = 938.67, 939 wide.
        #expect(PictureLayout.frame(of: Self.small, in: screen, scale: .fit, shape: .television).size == CGSize(width: 939, height: 704))
        // 704 ÷ 240 = 2.93: still twice.
        #expect(PictureLayout.frame(of: Self.small, in: screen, scale: .wholeMultiples, shape: .television).size == CGSize(width: 640, height: 480))
    }

    @Test func theShapesDifferWherePixelsArentSquare() {
        let wide = PictureGeometry(width: 640, height: 240)
        let narrow = PictureGeometry(width: 256, height: 240)
        let area = PictureLayout.area(in: Self.defaultScreen).size
        // Square pixels, 640 × 240 is 8:3: 1232 wide is 462 tall, which 652 holds.
        #expect(PictureLayout.size(of: wide, in: area, scale: .fit, shape: .squarePixels) == CGSize(width: 1232, height: 462))
        // TV shape draws its 240 lines 320 wide: twice, 640 × 480.
        #expect(PictureLayout.size(of: wide, in: area, scale: .wholeMultiples, shape: .television) == CGSize(width: 640, height: 480))
        // Square pixels: 1232 ÷ 640 = 1.93, once, 640 × 240.
        #expect(PictureLayout.size(of: wide, in: area, scale: .wholeMultiples, shape: .squarePixels) == CGSize(width: 640, height: 240))
        // 256 × 240 in square pixels: 1232 ÷ 256 = 4.81, 652 ÷ 240 = 2.72, twice, 512 × 480.
        #expect(PictureLayout.size(of: narrow, in: area, scale: .wholeMultiples, shape: .squarePixels) == CGSize(width: 512, height: 480))
        // Fitted square, 16:15: 652 tall, 652 × 256 ÷ 240 = 695.47, 695 wide.
        #expect(PictureLayout.size(of: narrow, in: area, scale: .fit, shape: .squarePixels) == CGSize(width: 695, height: 652))
    }

    @Test func anOddScreenPutsThePictureOnWholePoints() {
        // 1281 × 801: the area 1233 by 705, its top at (801 − 60) ÷ 2 − 705 ÷ 2 = 18. 1233 ÷ 320 = 3.85,
        // 705 ÷ 240 = 2.94: twice, 640 × 480, at 24 + 593 ÷ 2 = 320.5 and 18 + 225 ÷ 2 = 130.5, rounded.
        let frame = PictureLayout.frame(of: Self.small, in: CGSize(width: 1281, height: 801), scale: .wholeMultiples, shape: .television)
        #if os(macOS)
        #expect(frame == CGRect(x: 321, y: 131, width: 640, height: 480))
        #else
        // The whole screen: 1281 ÷ 320 = 4.0, 801 ÷ 240 = 3.34, three times, 960 × 720, at
        // (1281 − 960) ÷ 2 = 160.5 and (801 − 720) ÷ 2 = 40.5, rounded.
        #expect(frame == CGRect(x: 161, y: 41, width: 960, height: 720))
        #endif
    }

    @Test func aScreenTooSmallForAnyPictureDrawsNone() {
        #expect(PictureLayout.frame(of: Self.small, in: CGSize(width: 40, height: 90), scale: .fit, shape: .television).size == .zero)
    }
}

/// Settings › Video as a test changes it: a reference the player's closure reads, on the main actor as the
/// player is.
@MainActor
final class VideoSetting {
    var video = PlayerVideo.default
}

/// The player draws as Settings › Video says, read each time it is asked, so a change shows at once.
@MainActor
@Suite struct PlayerVideoTests {
    @Test func thePictureIsPlacedAsTheSettingsSayAndFollowsAChange() async throws {
        let setting = VideoSetting()
        let session = FakeSession()
        let player = PlayerViewModel(session: session, video: { setting.video })
        player.started(PlayerRun(biosFileName: "my-console-bios.bin", biosSize: 524_288))
        _ = await eventually { player.state != .nothingLoaded }
        #expect(player.pictureFrame(in: PictureLayoutTests.defaultScreen) == nil, "no picture, no frame: the screen says No picture yet")
        #expect(player.pictureLabel(shown: .zero) == "")
        let picture = try #require(PS1Picture(width: 320, height: 240, depth: .fifteenBit, bytes: [UInt8](repeating: 0, count: 320 * 240 * 2), frame: 1))
        await session.send(ConsoleSessionSnapshot(state: .running, frame: 1, picture: picture))
        #expect(await eventually { player.picture != nil })
        #expect(player.pictureFrame(in: PictureLayoutTests.defaultScreen)?.size == CGSize(width: 869, height: 652))
        #expect(player.pictureLabel(shown: CGSize(width: 869, height: 652)) == "The game’s picture, 320 by 240 pixels, shown 869 by 652")
        setting.video.scale = .wholeMultiples
        #expect(player.pictureFrame(in: PictureLayoutTests.defaultScreen)?.size == CGSize(width: 640, height: 480), "at once")
    }

    @Test func smoothingAndTheFrameCounterFollowTheSettings() {
        let setting = VideoSetting()
        let player = PlayerViewModel(session: FakeSession(), video: { setting.video })
        #expect(!player.smoothing && player.showsFrameCounter, "the defaults: no smoothing, the counter shown")
        setting.video.smoothing = true
        setting.video.showsFrameCounter = false
        #expect(player.smoothing && !player.showsFrameCounter)
        #expect(!PlayerViewModel(session: FakeSession()).smoothing, "a player given no settings draws by the defaults")
    }

    @Test func theDefaultsAreSettingsVideos() {
        #expect(PlayerVideo.default == PlayerVideo(scale: .fit, shape: .television, smoothing: false, showsFrameCounter: true))
    }
}
