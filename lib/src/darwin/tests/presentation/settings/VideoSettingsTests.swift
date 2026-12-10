// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import PresentationStyles
@testable import PresentationSettings
import Testing

/// Settings › Video over a store held in memory: its defaults, each choice kept under its own key and read
/// back by a new view-model, and a missing or unknown stored value read as the default.
@MainActor
@Suite struct VideoSettingsTests {
    @Test func anEmptyStoreReadsAsTheVideoDefaults() {
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #expect(settings.pictureScale == .fit, "Fit the window")
        #expect(settings.pictureShape == .television, "TV shape (4:3)")
        #expect(!settings.smoothsPicture, "smoothing off")
        #expect(settings.showsFrameCounter, "the frame counter shown, as the design has it")
    }

    @Test func theChoicesAreListedInTheDesignsOrder() {
        let settings = SettingsViewModel(store: InMemorySettingsStore())
        #expect(settings.pictureScales.map(\.name) == ["Fit the window", "Whole multiples"])
        #expect(settings.pictureShapes.map(\.name) == ["TV shape (4:3)", "Square pixels"])
    }

    @Test(arguments: PictureScale.allCases)
    func aScaleIsKeptAndReadBack(scale: PictureScale) {
        let store = InMemorySettingsStore()
        let settings = SettingsViewModel(store: store)
        settings.choose(scale)
        #expect(settings.pictureScale == scale)
        #expect(store.strings[SettingsViewModel.Key.pictureScale] == scale.rawValue)
        #expect(SettingsViewModel(store: store).pictureScale == scale)
    }

    @Test(arguments: PictureShape.allCases)
    func aShapeIsKeptAndReadBack(shape: PictureShape) {
        let store = InMemorySettingsStore()
        let settings = SettingsViewModel(store: store)
        settings.choose(shape)
        #expect(settings.pictureShape == shape)
        #expect(store.strings[SettingsViewModel.Key.pictureShape] == shape.rawValue)
        #expect(SettingsViewModel(store: store).pictureShape == shape)
    }

    @Test func theOptionsAreKeptAndReadBack() {
        let store = InMemorySettingsStore()
        let settings = SettingsViewModel(store: store)
        settings.smoothPicture(true)
        settings.showFrameCounter(false)
        #expect(settings.smoothsPicture && !settings.showsFrameCounter)
        let again = SettingsViewModel(store: store)
        #expect(again.smoothsPicture && !again.showsFrameCounter)
        again.smoothPicture(false)
        again.showFrameCounter(true)
        #expect(!SettingsViewModel(store: store).smoothsPicture)
        #expect(SettingsViewModel(store: store).showsFrameCounter)
    }

    @Test func theStoredValuesAreTheSettingsOwnNames() {
        let store = InMemorySettingsStore()
        let settings = SettingsViewModel(store: store)
        settings.choose(PictureScale.wholeMultiples)
        settings.choose(PictureShape.squarePixels)
        settings.smoothPicture(true)
        settings.showFrameCounter(false)
        #expect(store.strings == ["pictureScale": "wholeMultiples", "pictureShape": "squarePixels"])
        #expect(store.bools == ["smoothing": true, "frameCounter": false])
    }

    @Test func anUnknownStoredValueReadsAsTheDefault() {
        let store = InMemorySettingsStore(strings: ["pictureScale": "stretch", "pictureShape": "16:9", "smoothing": "yes", "frameCounter": "no"])
        let settings = SettingsViewModel(store: store)
        #expect(settings.pictureScale == .default)
        #expect(settings.pictureShape == .default)
        #expect(!settings.smoothsPicture, "a string where a flag belongs reads as the default")
        #expect(settings.showsFrameCounter)
        settings.choose(PictureScale.wholeMultiples)
        #expect(store.strings["pictureScale"] == "wholeMultiples", "choosing over an unknown value keeps the choice")
    }

    @Test func theVideoTabIsRemembered() {
        let store = InMemorySettingsStore()
        SettingsViewModel(store: store).show(.video)
        #expect(SettingsViewModel(store: store).tab == .video)
    }
}
