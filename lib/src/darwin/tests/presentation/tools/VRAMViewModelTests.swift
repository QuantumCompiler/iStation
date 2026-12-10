// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import BusinessSession
import Foundation
@testable import PresentationTools
import PresentationStyles
import Testing

/// A VRAM built in code: every halfword `y * 1024 + x` folded to 15 bits, the mask bit set on odd rows,
/// so each pixel differs from its neighbours and the converter's handling of the mask bit shows.
private func pattern(_ seed: UInt16 = 0) -> [UInt16] {
    (0..<(1024 * 512)).map { i in
        let value = UInt16(truncatingIfNeeded: i &* 7 &+ Int(seed)) & 0x7FFF
        return (i / 1024) % 2 == 1 ? value | 0x8000 : value
    }
}

/// What `RGBAConversion` makes of `halfwords`, read as VRAM's rows of 1024 little-endian halfwords.
private func converted(_ halfwords: [UInt16]) -> [UInt8]? {
    halfwords.withUnsafeBytes { RGBAConversion.rgba($0, width: 1024, height: 512, bytesPerRow: 2048, depth: .fifteenBit) }
}

/// The VRAM tab, over a scripted session that gives VRAM built in code: read on demand, converted as
/// 15-bit colour by the shared converter, shown at three quarters of 1024 × 512, held once the console
/// has stopped, read again while the tab shows and whenever a run pauses.
@MainActor
@Suite struct VRAMViewModelTests {
    @Test func theTabIsTheDesignsLast() {
        #expect(ToolsViewModel.Tab.allCases.last == .vram && ToolsViewModel.Tab.vram.name == "VRAM")
        let tools = ToolsViewModel(session: FakeSession(), recorder: TraceRecorderViewModel(folder: URL(fileURLWithPath: "/nowhere"), home: nil, bios: nil))
        tools.show(.vram)
        #expect(tools.tab == .vram)
    }

    @Test func itIsShownAtThreeQuartersOfItsSize() {
        #expect(VRAMViewModel.width == 1024 && VRAMViewModel.height == 512)
        #expect(VRAMViewModel.shownSize == CGSize(width: 768, height: 384))
    }

    @Test func beforeAnythingHasRunThereIsNoVRAM() async {
        let session = FakeSession()
        let vram = VRAMViewModel(session: session)
        await vram.refresh()
        #expect(vram.image == nil && vram.rgba == nil && !vram.isHeld)
        #expect(vram.caption == "Shown at three quarters size. The console’s VRAM as it last held it, read whenever a run pauses.")
        #expect(await session.vramReads == 1)
    }

    @Test func vramIsReadAndConvertedAsFifteenBitColour() async throws {
        let session = FakeSession()
        let halfwords = pattern()
        await session.setVRAM(halfwords)
        let vram = VRAMViewModel(session: session)
        await vram.refresh()
        let image = try #require(vram.image)
        #expect(image.width == 1024 && image.height == 512)
        #expect(vram.rgba == converted(halfwords), "the shared converter's RGBA, the mask bit ignored")
        #expect(!vram.isHeld)
    }

    @Test func aChangedVRAMIsShownAndAnUnchangedOneKept() async throws {
        let session = FakeSession()
        await session.setVRAM(pattern())
        let vram = VRAMViewModel(session: session)
        await vram.refresh()
        let first = try #require(vram.image)
        await vram.refresh()
        #expect(vram.image === first, "the same VRAM isn't converted again")
        await session.setVRAM(pattern(3))
        await vram.refresh()
        #expect(vram.image !== first && vram.rgba == converted(pattern(3)))
    }

    @Test func onceStoppedTheLastVRAMIsHeld() async throws {
        let session = FakeSession()
        await session.setVRAM(pattern())
        let vram = VRAMViewModel(session: session)
        await vram.refresh()
        await session.setVRAM(nil)
        await vram.refresh()
        #expect(vram.isHeld && vram.rgba == converted(pattern()), "the console released, what was read stays")
        #expect(vram.caption == "Shown at three quarters size. The console’s VRAM as it last held it, read whenever a run pauses. The console has stopped since: this is its VRAM as it last read.")
        await session.setVRAM(pattern(5))
        await vram.refresh()
        #expect(!vram.isHeld && vram.rgba == converted(pattern(5)))
    }

    @Test func whileShownItIsReadAgainAndAgain() async {
        let session = FakeSession()
        await session.setVRAM(pattern())
        let vram = VRAMViewModel(session: session)
        let watching = Task { await vram.watch(every: .milliseconds(1)) }
        #expect(await eventually { vram.image != nil })
        await session.setVRAM(pattern(9))
        #expect(await eventually { vram.rgba == converted(pattern(9)) }, "a change shows while the tab shows")
        watching.cancel()
        await watching.value
        let reads = await session.vramReads
        try? await Task.sleep(for: .milliseconds(20))
        #expect(await session.vramReads == reads, "once the tab goes, nothing reads VRAM")
    }

    @Test func whileShownItIsReadOnceASecondAsNoFrameIsDrawn() {
        #expect(VRAMViewModel.refreshInterval == .seconds(1), "the pane shows only while no run plays")
    }

    @Test func aNewRunLetsGoOfAnEarlierRunsVRAM() async {
        let session = FakeSession(sessionSnapshot(.stopped, frame: 9, instructions: 0))
        await session.setVRAM(pattern())
        let vram = VRAMViewModel(session: session)
        await vram.refresh()
        #expect(vram.image != nil)
        let following = Task { await vram.follow() }
        while await session.streamsTaken == 0 { try? await Task.sleep(for: .milliseconds(1)) }
        await session.send(sessionSnapshot(.running, frame: 1, instructions: 0))
        #expect(await eventually { vram.image == nil }, "the earlier run's VRAM never shows as this one's")
        #expect(vram.rgba == nil && !vram.isHeld)
        await session.setVRAM(pattern(4))
        await session.pause()
        #expect(await eventually { vram.rgba == converted(pattern(4)) }, "this run's VRAM shows once it pauses")
        await session.resume()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(vram.rgba == converted(pattern(4)), "resuming the same run keeps what was read")
        following.cancel()
        await session.finishStreams()
        await following.value
    }

    @Test func aRunThatPausesHasItsVRAMRead() async {
        let session = FakeSession(sessionSnapshot(.running, frame: 1, instructions: 0))
        await session.setVRAM(pattern())
        let vram = VRAMViewModel(session: session)
        let following = Task { await vram.follow() }
        while await session.streamsTaken == 0 { try? await Task.sleep(for: .milliseconds(1)) }
        await session.send(sessionSnapshot(.running, frame: 2, instructions: 0))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(await session.vramReads == 0, "running frames read nothing: 1 MB isn't streamed")
        await session.pause()
        #expect(await eventually { vram.image != nil }, "a pause reads VRAM, as Stop's and Reset's questions pause")
        await session.send(sessionSnapshot(.paused, frame: 2, instructions: 0))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(await session.vramReads == 1, "a pause is read once, not every snapshot while paused")
        following.cancel()
        await session.finishStreams()
        await following.value
        #expect(await session.vramReads == 1)
    }
}
#endif
