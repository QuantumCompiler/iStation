// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import Foundation

/// A recording's options, as the Trace tab's form sets them and `istation-run run` takes them
/// (lib/src/darwin/tools/istation-run, `--frames`, `--instructions`, `--full-state-interval`,
/// `--frame-trace`, `--trace-from`): so the app's recording and the tool's, given the same BIOS, write
/// the same traces. The files are the design's, `cpu.trace` and `frames.trace`, in the folder the app
/// hands in. Personal builds only (ADR 0026).
public struct TraceOptions: Sendable, Equatable {
    /// The instruction trace's file name.
    public static let instructionTraceName = "cpu.trace"
    /// The frame trace's file name.
    public static let frameTraceName = "frames.trace"
    /// The tool, as it is run from its folder, lib/src/darwin/tools/istation-run, once built for release.
    public static let tool = ".build/release/istation-run"

    /// Frames to run from power-on: `--frames`.
    public var frames: Int
    /// Whether the instruction trace is written: `--instructions`.
    public var recordsInstructions: Bool
    /// A full-state record after every this many instruction records, 0 for none: `--full-state-interval`.
    public var fullStateInterval: Int
    /// Whether the frame trace is written, one record a frame: `--frame-trace`.
    public var recordsFrames: Bool
    /// The frame the instruction trace starts at, so a late stretch is seen without tracing all of it:
    /// `--trace-from`. The frame trace records every frame.
    public var traceFrom: Int

    /// Options as given; the defaults are the design's form: 60 frames, both traces, a full state every
    /// 1,000 instructions, from frame 0.
    public init(frames: Int = 60, recordsInstructions: Bool = true, fullStateInterval: Int = 1000, recordsFrames: Bool = true, traceFrom: Int = 0) {
        self.frames = frames
        self.recordsInstructions = recordsInstructions
        self.fullStateInterval = fullStateInterval
        self.recordsFrames = recordsFrames
        self.traceFrom = traceFrom
    }

    /// The instruction trace's file in `folder`.
    public static func instructionTrace(in folder: URL) -> URL {
        folder.appendingPathComponent(instructionTraceName, isDirectory: false)
    }

    /// The frame trace's file in `folder`.
    public static func frameTrace(in folder: URL) -> URL {
        folder.appendingPathComponent(frameTraceName, isDirectory: false)
    }

    /// The files a recording with these options writes in `folder`: the instruction trace, then the
    /// frame trace, each only when recorded.
    public func files(in folder: URL) -> [URL] {
        (recordsInstructions ? [Self.instructionTrace(in: folder)] : []) + (recordsFrames ? [Self.frameTrace(in: folder)] : [])
    }

    /// The same run from Terminal: `istation-run run` with these options over `bios`, writing into
    /// `folder`, as the tool's own parser takes it — every path double-quoted, a path under `home` written
    /// from `"$HOME/…"`, which a shell expands inside double quotes, as it doesn't a `~`. The options come
    /// in the design's order, each only when it says something the tool's default doesn't.
    public func command(bios: URL, folder: URL, home: URL?) -> String {
        var words = [Self.tool, "run", "--bios", Self.quoted(bios, home: home), "--frames", String(frames)]
        if recordsInstructions {
            words += ["--instructions", Self.quoted(Self.instructionTrace(in: folder), home: home)]
            if fullStateInterval > 0 { words += ["--full-state-interval", String(fullStateInterval)] }
        }
        if recordsFrames { words += ["--frame-trace", Self.quoted(Self.frameTrace(in: folder), home: home)] }
        if traceFrom > 0 { words += ["--trace-from", String(traceFrom)] }
        return words.joined(separator: " ")
    }

    /// The frame trace's own command from Terminal, `istation-run frames` over the frame trace these
    /// options write into `folder`, its path quoted as `command(bios:folder:home:)` quotes one, to which
    /// the person adds the traces to set beside it (C44); nil while no frame trace is written.
    public func framesCommand(folder: URL, home: URL?) -> String? {
        guard recordsFrames else { return nil }
        return [Self.tool, "frames", Self.quoted(Self.frameTrace(in: folder), home: home)].joined(separator: " ")
    }

    /// `url`'s path in double quotes, as a shell reads it back: from `$HOME` when it is `home` or lies
    /// inside it, with each of the four characters a shell still reads inside double quotes — `\`,
    /// `"`, `$` and `` ` `` — escaped, and each `!`, which an interactive zsh or bash expands as history
    /// even there, written outside them as `\!` (`"…"\!"…"`). Paths are compared as written, `.` and `..`
    /// resolved, never through the file system, which would spell a path through a link (/private/var)
    /// one way while its file exists and another before it does.
    static func quoted(_ url: URL, home: URL?) -> String {
        let path = url.standardized.path
        if let home, let rest = Self.path(path, under: home.standardized.path) {
            return "\"$HOME" + escaped(rest) + "\""
        }
        return "\"" + escaped(path) + "\""
    }

    /// What follows `home` in `path` — "" for the folder itself, else from its "/" — or nil when `path`
    /// isn't under it: a neighbour whose name only starts with the home folder's isn't.
    private static func path(_ path: String, under home: String) -> String? {
        var home = home
        while home.count > 1 && home.hasSuffix("/") { home.removeLast() }
        guard home != "/", !home.isEmpty else { return nil }
        if path == home { return "" }
        guard path.hasPrefix(home + "/") else { return nil }
        return String(path.dropFirst(home.count))
    }

    /// `text`, for inside double quotes: a backslash before each character a shell reads there, and each
    /// `!` taken outside them — the quotes closed, `\!`, the quotes opened again — since only a backslash
    /// outside the quotes keeps an interactive shell from expanding it, and inside them bash keeps the
    /// backslash.
    private static func escaped(_ text: String) -> String {
        var escaped = ""
        for character in text {
            if character == "!" {
                escaped += "\"\\!\""
                continue
            }
            if "\\\"$`".contains(character) { escaped.append("\\") }
            escaped.append(character)
        }
        return escaped
    }
}
#endif
