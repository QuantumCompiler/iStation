// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import Foundation

/// The BIOS a recording powers on with: the person's own, which the app hands in — where it is, for the
/// equivalent command and the job's first step, and how to read its bytes when a recording starts, off
/// the main actor. The app reads it as the library keeps it (by its bookmark); tests and previews hand in
/// an image built in code. Nothing here locates or copies a file of the person's.
public struct TraceBIOS: Sendable {
    /// Where the BIOS is: the command's `--bios`, and its file name the job's first step.
    public let url: URL
    /// Reads its bytes, 512 KB for a BIOS; whatever it throws fails the recording at power-on.
    let read: @Sendable () throws -> [UInt8]

    /// The BIOS at `url`, its bytes read by `read` when a recording starts.
    public init(url: URL, read: @escaping @Sendable () throws -> [UInt8]) {
        self.url = url
        self.read = read
    }

    /// The BIOS's file name.
    public var fileName: String { url.lastPathComponent }
}
#endif
