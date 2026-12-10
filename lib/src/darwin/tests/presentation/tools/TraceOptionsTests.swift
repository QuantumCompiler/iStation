// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

#if PERSONAL_BUILD
import Foundation
@testable import PresentationTools
import SupportSandbox
import Testing

/// A home folder for the commands, made up: nothing here reads or writes it.
private let home = URL(fileURLWithPath: "/Users/player", isDirectory: true)
/// The personal build's own Traces folder under that home, as the app hands it in.
private let traces = home.appendingPathComponent("Library/Application Support/local.istation.macos.personal/Traces", isDirectory: true)
/// The person's BIOS, kept where they keep it.
private let bios = home.appendingPathComponent("Documents/Console/my-console-bios.bin")

/// The Trace tab's equivalent Terminal command: `istation-run run` with the form's options, as the tool
/// takes them (tools/istation-run/Sources/main.swift), every path double-quoted and written from `$HOME`
/// under the home folder the app hands in — never a quoted `~`, which a shell doesn't expand.
@Suite("Trace options") struct TraceOptionsTests {
    @Test("The form's defaults are the design's: 60 frames, both traces, a full state every 1,000, from frame 0")
    func theDefaultsAreTheDesigns() {
        let options = TraceOptions()
        #expect(options.frames == 60)
        #expect(options.recordsInstructions)
        #expect(options.fullStateInterval == 1000)
        #expect(options.recordsFrames)
        #expect(options.traceFrom == 0)
    }

    @Test("The default command records both traces into the folder, written from $HOME")
    func theDefaultCommand() {
        let command = TraceOptions().command(bios: bios, folder: traces, home: home)
        #expect(command == #".build/release/istation-run run --bios "$HOME/Documents/Console/my-console-bios.bin" --frames 60"#
            + #" --instructions "$HOME/Library/Application Support/local.istation.macos.personal/Traces/cpu.trace" --full-state-interval 1000"#
            + #" --frame-trace "$HOME/Library/Application Support/local.istation.macos.personal/Traces/frames.trace""#)
    }

    @Test("Without the instruction trace there is no --instructions and no --full-state-interval")
    func withoutTheInstructionTrace() {
        let command = TraceOptions(recordsInstructions: false).command(bios: bios, folder: traces, home: home)
        #expect(!command.contains("--instructions"))
        #expect(!command.contains("--full-state-interval"))
        #expect(command.contains(" --frame-trace "))
    }

    @Test("A full-state interval of 0 writes no --full-state-interval, as istation-run's default is 0")
    func noFullStates() {
        let command = TraceOptions(fullStateInterval: 0).command(bios: bios, folder: traces, home: home)
        #expect(command.contains(" --instructions "))
        #expect(!command.contains("--full-state-interval"))
    }

    @Test("Without the frame trace there is no --frame-trace")
    func withoutTheFrameTrace() {
        let command = TraceOptions(recordsFrames: false).command(bios: bios, folder: traces, home: home)
        #expect(!command.contains("--frame-trace"))
        #expect(command.hasSuffix(" --full-state-interval 1000"))
    }

    @Test("A later start writes --trace-from last, and frame 0 none")
    func aLaterStart() {
        let later = TraceOptions(frames: 600, traceFrom: 540).command(bios: bios, folder: traces, home: home)
        #expect(later.hasSuffix(#"/Traces/frames.trace" --trace-from 540"#))
        #expect(later.contains(" --frames 600 "))
        #expect(!TraceOptions().command(bios: bios, folder: traces, home: home).contains("--trace-from"))
    }

    @Test("A path outside the home folder is quoted as it is, and with no home folder every path is")
    func pathsOutsideTheHomeFolder() {
        let elsewhere = URL(fileURLWithPath: "/Volumes/Scratch/Traces", isDirectory: true)
        let command = TraceOptions().command(bios: bios, folder: elsewhere, home: home)
        #expect(command.contains(#" --instructions "/Volumes/Scratch/Traces/cpu.trace" "#))
        #expect(command.contains(#"--bios "$HOME/Documents/Console/my-console-bios.bin""#))
        let homeless = TraceOptions().command(bios: bios, folder: traces, home: nil)
        #expect(homeless.contains(#"--bios "/Users/player/Documents/Console/my-console-bios.bin""#))
        #expect(!homeless.contains("$HOME"))
    }

    @Test("A folder beside the home folder that only starts with its name isn't under it")
    func aNeighbourOfTheHomeFolder() {
        let neighbour = URL(fileURLWithPath: "/Users/player2/Traces", isDirectory: true)
        let command = TraceOptions().command(bios: bios, folder: neighbour, home: home)
        #expect(command.contains(#""/Users/player2/Traces/cpu.trace""#))
    }

    @Test("The home folder itself is $HOME, and a home URL ending in a slash changes nothing")
    func theHomeFolderItself() {
        #expect(TraceOptions.quoted(home, home: home) == #""$HOME""#)
        #expect(TraceOptions.quoted(bios, home: URL(fileURLWithPath: "/Users/player/")) == #""$HOME/Documents/Console/my-console-bios.bin""#)
    }

    @Test("A home folder reached through a symbolic link, as /private/var is, writes every path under it from $HOME, whether its files exist yet or not")
    func aHomeThroughALink() throws {
        let sandbox = try Sandbox()
        guard sandbox.root.path.hasPrefix("/var/") else { return }
        let linked = URL(fileURLWithPath: "/private" + sandbox.root.path, isDirectory: true)
        let bios = try sandbox.write(Data([0]), to: "Console/bios.bin")
        let command = TraceOptions().command(bios: linked.appendingPathComponent("Console/bios.bin"), folder: linked.appendingPathComponent("Traces"), home: linked)
        #expect(exists(bios))
        #expect(command.contains(#"--bios "$HOME/Console/bios.bin""#))
        #expect(command.contains(#"--instructions "$HOME/Traces/cpu.trace""#))
        #expect(command.contains(#"--frame-trace "$HOME/Traces/frames.trace""#))
    }

    @Test("What a shell would read inside double quotes is escaped: \\, \", $ and `")
    func specialCharactersAreEscaped() {
        let odd = URL(fileURLWithPath: #"/Volumes/A "quoted" $folder `x` \ end/bios.bin"#)
        #expect(TraceOptions.quoted(odd, home: home) == #""/Volumes/A \"quoted\" \$folder \`x\` \\ end/bios.bin""#)
    }

    @Test("A ! is written outside the double quotes, escaped, since an interactive zsh or bash expands it inside them as history")
    func anExclamationMarkIsEscapedOutsideTheQuotes() {
        let loud = URL(fileURLWithPath: "/Volumes/Wow!/bios!.bin")
        #expect(TraceOptions.quoted(loud, home: home) == #""/Volumes/Wow"\!"/bios"\!".bin""#)
        let underHome = home.appendingPathComponent("Traces!/cpu.trace")
        #expect(TraceOptions.quoted(underHome, home: home) == #""$HOME/Traces"\!"/cpu.trace""#)
    }

    @Test("The frame trace's command is istation-run frames over it, quoted as the run's paths are; without a frame trace there is none")
    func theFramesCommand() throws {
        let command = try #require(TraceOptions().framesCommand(folder: traces, home: home))
        #expect(command == #".build/release/istation-run frames "$HOME/Library/Application Support/local.istation.macos.personal/Traces/frames.trace""#)
        let loud = URL(fileURLWithPath: "/Volumes/Wow! Traces", isDirectory: true)
        let words = try ShellWords.split(try #require(TraceOptions().framesCommand(folder: loud, home: home)), home: home.path)
        #expect(words == [".build/release/istation-run", "frames", "/Volumes/Wow! Traces/frames.trace"])
        #expect(TraceOptions(recordsFrames: false).framesCommand(folder: traces, home: home) == nil)
    }

    @Test("The tests' shell reads a ! only escaped outside the quotes, as an interactive one does")
    func theShellReadsAnEscapedExclamationMark() throws {
        #expect(try ShellWords.split(#""/Wow"\!"/x""#, home: home.path) == ["/Wow!/x"])
        #expect(throws: ShellWords.Unreadable.self) { try ShellWords.split(#""/Wow!/x""#, home: home.path) }
        #expect(throws: ShellWords.Unreadable.self) { try ShellWords.split("/Wow!", home: home.path) }
    }

    @Test("No path is ever written with ~", arguments: [true, false])
    func neverATilde(underHome: Bool) {
        let folder = underHome ? traces : URL(fileURLWithPath: "/tmp/Traces", isDirectory: true)
        #expect(!TraceOptions(traceFrom: 3).command(bios: bios, folder: folder, home: home).contains("~"))
    }

    @Test("The trace files are cpu.trace and frames.trace in the folder, each only when recorded")
    func theFiles() {
        #expect(TraceOptions().files(in: traces).map(\.lastPathComponent) == ["cpu.trace", "frames.trace"])
        #expect(TraceOptions(recordsInstructions: false).files(in: traces).map(\.lastPathComponent) == ["frames.trace"])
        #expect(TraceOptions(recordsFrames: false).files(in: traces).map(\.lastPathComponent) == ["cpu.trace"])
        #expect(TraceOptions().files(in: traces).allSatisfy { $0.deletingLastPathComponent().standardizedFileURL == traces.standardizedFileURL })
    }

    @Test(
        "Read as a shell reads it, the command is a run istation-run takes, its options the form's and its paths the files",
        arguments: [
            TraceOptions(),
            TraceOptions(frames: 2, recordsInstructions: false, traceFrom: 1),
            TraceOptions(frames: 600, fullStateInterval: 0, recordsFrames: false, traceFrom: 540),
            TraceOptions(frames: 1, fullStateInterval: 1),
        ]
    )
    func istationRunTakesTheCommand(options: TraceOptions) throws {
        let odd = URL(fileURLWithPath: #"/Users/player/My "odd" $Traces"#, isDirectory: true)
        let loud = URL(fileURLWithPath: "/Volumes/Wow! Traces!", isDirectory: true)
        for folder in [traces, odd, loud, URL(fileURLWithPath: "/Volumes/Scratch/Traces", isDirectory: true)] {
            let words = try ShellWords.split(options.command(bios: bios, folder: folder, home: home), home: home.path)
            let run = try IstationRunOptions(words)
            var expected = ["bios": bios.path, "frames": String(options.frames)]
            if options.recordsInstructions {
                expected["instructions"] = folder.appendingPathComponent("cpu.trace").path
                if options.fullStateInterval > 0 { expected["full-state-interval"] = String(options.fullStateInterval) }
            }
            if options.recordsFrames { expected["frame-trace"] = folder.appendingPathComponent("frames.trace").path }
            if options.traceFrom > 0 { expected["trace-from"] = String(options.traceFrom) }
            #expect(run.options == expected, "\(folder.path)")
        }
    }
}

// MARK: - The command as a shell and istation-run read it

/// A command line split into words as a POSIX shell splits it: unquoted words by blanks, a double-quoted
/// stretch kept whole with `\\`, `\"`, `\$` and `` \` `` unescaped, a backslash outside the quotes
/// taking the next character as it is, and `$HOME` expanded to `home`. A `!`, which an interactive zsh or
/// bash expands as history unless a backslash outside the quotes escapes it, is an error anywhere else.
/// Just enough to read the commands the Trace tab writes; anything else it can't read is an error.
enum ShellWords {
    struct Unreadable: Error, CustomStringConvertible { let description: String }

    static func split(_ line: String, home: String) throws -> [String] {
        var words: [String] = []
        var word = ""
        var inWord = false
        var quoted = false
        var characters = Array(line)[...]
        while let character = characters.popFirst() {
            switch character {
            case "\"":
                quoted.toggle()
                inWord = true
            case "\\" where quoted:
                guard let next = characters.popFirst() else { throw Unreadable(description: "a \\ at the end") }
                if "\\\"$`".contains(next) { word.append(next) } else { word += "\\" + String(next) }
            case "\\" where !quoted:
                guard let next = characters.popFirst() else { throw Unreadable(description: "a \\ at the end") }
                word.append(next)
                inWord = true
            case "!":
                throw Unreadable(description: "a ! an interactive shell expands as history")
            case "$":
                let name = "HOME"
                guard characters.starts(with: name) else { throw Unreadable(description: "a $ that isn't $HOME") }
                characters.removeFirst(name.count)
                word += home
                inWord = true
            case "~" where !quoted && !inWord:
                throw Unreadable(description: "an unquoted ~, which this reader doesn't expand")
            case " " where !quoted:
                if inWord { words.append(word) }
                word = ""
                inWord = false
            case "`":
                throw Unreadable(description: "an unescaped `, a command substitution")
            case "'" where !quoted:
                throw Unreadable(description: "a \(character) outside double quotes")
            default:
                word.append(character)
                inWord = true
            }
        }
        guard !quoted else { throw Unreadable(description: "an unclosed quote") }
        if inWord { words.append(word) }
        return words
    }
}

/// `istation-run run`'s arguments as its own parser takes them (`options(_:known:)` in
/// tools/istation-run/Sources/main.swift): the tool, `run`, then `--name value` pairs, each name one it
/// knows, each with its value, none twice; `--bios` required. A misspelt option is an error there too.
struct IstationRunOptions {
    struct Refused: Error, CustomStringConvertible { let description: String }

    /// `run`'s options, as istation-run's `run` case lists them.
    static let known: Set<String> = ["bios", "exe", "frames", "instructions", "full-state-interval", "frame-trace", "tty", "ram-dump", "trace-from"]

    let options: [String: String]

    init(_ words: [String]) throws {
        guard words.count >= 2, words[0] == ".build/release/istation-run", words[1] == "run" else {
            throw Refused(description: "not istation-run run: \(words.prefix(2))")
        }
        var options: [String: String] = [:]
        var rest = words.dropFirst(2)
        while let flag = rest.popFirst() {
            guard flag.hasPrefix("--") else { throw Refused(description: "unexpected argument: \(flag)") }
            let name = String(flag.dropFirst(2))
            guard Self.known.contains(name) else { throw Refused(description: "unknown option: \(flag)") }
            guard let value = rest.popFirst() else { throw Refused(description: "\(flag) needs a value") }
            guard options[name] == nil else { throw Refused(description: "\(flag) given twice") }
            if ["frames", "full-state-interval", "trace-from"].contains(name), (Int(value) ?? -1) < 0 {
                throw Refused(description: "\(flag) needs a whole number of at least 0, not \(value)")
            }
            options[name] = value
        }
        guard options["bios"] != nil else { throw Refused(description: "no --bios") }
        self.options = options
    }
}
#endif
