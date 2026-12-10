// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import CoreGraphics
import Foundation
import ImageIO
import PresentationStyles
import UniformTypeIdentifiers

/// Save Screenshot's file: a picture written as a PNG into the Screenshots folder the app hands in, at
/// the picture's own size in pixels, its raw rows converted to RGBA by `styles`' one converter
/// (`RGBAConversion`), as the screen's shader converts them. The folder is made on first use. Named as
/// the design names it: what plays, the day and the time — "gpu-test 2026-11-29 at 09.41.12.png".
enum Screenshot {
    /// Why a screenshot wasn't written.
    enum Failure: Error, Equatable {
        /// The picture's rows couldn't be read as its size and depth say.
        case unreadablePicture
        /// The Screenshots folder couldn't be made.
        case folderNotMade
        /// The PNG couldn't be written into the folder.
        case notWritten
    }

    /// Writes `picture` as a PNG into `folder`, made first if it isn't there, named for `name` at `date`,
    /// and returns where. A name already taken in the folder — two screenshots in one second — gets " 2",
    /// " 3" and so on before its extension, so no screenshot replaces another.
    static func write(_ picture: FramePicture, named name: String, at date: Date, into folder: URL) throws(Failure) -> URL {
        guard let image = image(of: picture) else { throw .unreadablePicture }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw .folderNotMade
        }
        let url = freeURL(for: fileName(name, at: date), in: folder)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw .notWritten
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw .notWritten }
        return url
    }

    /// `picture` as an image at its own size in pixels: its rows through `RGBAConversion`.
    static func image(of picture: FramePicture) -> CGImage? {
        let geometry = picture.geometry
        let rgba = picture.withUnsafeBytes { rows in
            RGBAConversion.rgba(
                rows, width: geometry.width, height: geometry.height, bytesPerRow: picture.bytesPerRow,
                depth: picture.isTwentyFourBit ? .twentyFourBit : .fifteenBit
            )
        }
        return rgba.flatMap { RGBAConversion.image($0, width: geometry.width, height: geometry.height) }
    }

    /// The design's file name: `name`, the day and the time, "gpu-test 2026-11-29 at 09.41.12.png", in the
    /// Mac's own time zone; a slash or colon in `name`, which a file name can't hold, becomes a dash.
    static func fileName(_ name: String, at date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let safe = String(name.map { $0 == "/" || $0 == ":" ? "-" : $0 })
        return "\(safe) \(formatter.string(from: date)).png"
    }

    /// `fileName` in `folder`, or, while that is taken, the same name with " 2", " 3"… before ".png".
    private static func freeURL(for fileName: String, in folder: URL) -> URL {
        let stem = String(fileName.dropLast(".png".count))
        var url = folder.appendingPathComponent(fileName)
        var number = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(stem) \(number).png")
            number += 1
        }
        return url
    }
}
