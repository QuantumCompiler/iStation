// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import PresentationStyles

/// The apps' Swift files read as their menus are written, never built or launched: each brace's frame,
/// so a menu item's `.shortcut(…)`, or a shortcut worked out from the list (`Shortcut.name.keyboardShortcut`),
/// is found in the command block around it — a `CommandMenu`, or a `CommandGroup` at one of the system's
/// placements, in the macOS app's `.commands { }` or in a `Commands` type the app installs there — or
/// through the trailing closure of a `Commands` type that puts what it is given in one of its blocks
/// (`PlayerCommands`' Game menu, `BIOSCommands`' Console menu), or, for a view that is a menu item of its
/// own (`LibraryMenuItem`), at each place the menus make that view, its library places worked out from the
/// `ForEach` around it; with the `#if` conditions each sits under along the way. Previews are left out. It
/// reads the source line by line, not types, as the architecture checks do — comments dropped, strings
/// blanked, raw strings and directives a parenthesis follows (`#if(DEBUG)`) included — so review holds
/// what it can't follow: a binding written across lines, a shortcut or a condition worked out at run time
/// (a loop that makes an item twice, a run-time `if`), an `#if` no build takes (`#if false`, `#if os(iOS)`
/// in the macOS app), code nothing runs (a function nothing calls), and, for the Esc check, which reads
/// the app's file alone, a scene type declared in another file.
struct MenuSource {
    /// A Swift file: its path, relative to the package, and its text.
    struct File {
        let path: String
        var text: String
    }

    /// An open brace: its line, the code before it on that line, and the code after it.
    struct Frame {
        let line: Int
        let head: String
        let tail: String
    }

    /// Where a pattern occurs: its file and line, the braces open around it (innermost last), the `#if`
    /// conditions it sits under (an `#else` branch's marked) and the pattern's capture groups.
    struct Occurrence {
        let path: String
        let line: Int
        let frames: [Frame]
        let conditions: [(condition: String, inElse: Bool)]
        let groups: [String]

        /// Where it is, as a failure names it: "PlayerWindow.swift:74".
        var location: String { "\(path.components(separatedBy: "/").last ?? path):\(line)" }
    }

    /// One line as the scan sees it: its code without comments, the same with every string's contents
    /// blanked (the two the same length in characters), and the frames and conditions open at its start.
    private struct Line {
        let number: Int
        let code: [Character]
        let masked: String
        let frames: [Frame]
        let conditions: [(condition: String, inElse: Bool)]
    }

    let files: [File]
    /// Each file's lines as the scan sees them, with its code joined, comments dropped and strings
    /// blanked, so a search for a literal passes over a file that doesn't hold it: an `NSString`, made
    /// once, and searched literally, since `String.contains(_:)`, which compares as Unicode does, takes
    /// milliseconds over every file and the resolver asks thousands of times.
    private let lines: [(path: String, lines: [Line], masked: NSString)]

    /// The files, scanned.
    init(files: [File]) {
        self.files = files
        lines = files.map { file in
            let lines = Self.scan(file.text)
            return (file.path, lines, NSString(string: lines.map(\.masked).joined(separator: "\n")))
        }
    }

    /// The package's and the apps' Swift files, read from `package` (lib/src/darwin).
    static func load(package: URL) throws -> MenuSource {
        var files: [File] = []
        for folder in ["sour" + "ce", "apps"] {
            let base = package.appendingPathComponent(folder)
            let urls = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
            for url in urls where url.pathExtension == "swift" {
                let path = folder + "/" + String(url.standardizedFileURL.path.dropFirst(base.standardizedFileURL.path.count + 1))
                files.append(File(path: path, text: try String(contentsOf: url, encoding: .utf8)))
            }
        }
        return MenuSource(files: files.sorted { $0.path < $1.path })
    }

    /// The same files with `old` replaced by `new` in the one whose path ends with `suffix`; nil unless
    /// `old` is there exactly once, so a plant that no longer lands fails instead of passing unchanged.
    func planting(in suffix: String, _ old: String, _ new: String) -> MenuSource? {
        guard let index = files.firstIndex(where: { $0.path.hasSuffix(suffix) }),
              files[index].text.components(separatedBy: old).count == 2 else { return nil }
        var planted = files
        planted[index].text = planted[index].text.replacingOccurrences(of: old, with: new)
        return MenuSource(files: planted)
    }

    /// The number of the line, in the file whose path ends with `suffix`, that holds `literal`; nil unless
    /// exactly one does, so a test that finds a line by what it holds fails instead of naming another.
    func line(holding literal: String, in suffix: String) -> Int? {
        guard let file = files.first(where: { $0.path.hasSuffix(suffix) }) else { return nil }
        let numbers = file.text.components(separatedBy: "\n").enumerated().filter { $0.element.contains(literal) }.map { $0.offset + 1 }
        return numbers.count == 1 ? numbers[0] : nil
    }

    // MARK: Reading

    /// Every occurrence of `pattern` in the files' code — comments dropped, strings blanked — on a line
    /// containing `literal`, with the frames and conditions around it and its groups from the code.
    func occurrences(of pattern: String, onLinesContaining literal: String? = nil) -> [Occurrence] {
        guard let regex = Self.regex(pattern) else { return [] }
        var found: [Occurrence] = []
        for (path, lines, text) in lines where literal.map({ text.range(of: $0, options: .literal).location != NSNotFound }) ?? true {
            for line in lines where literal.map({ line.masked.range(of: $0, options: .literal) != nil }) ?? true {
                let masked = line.masked
                for match in regex.matches(in: masked, range: NSRange(masked.startIndex..., in: masked)) {
                    guard let range = Range(match.range, in: masked) else { continue }
                    let offset = masked.distance(from: masked.startIndex, to: range.lowerBound)
                    let groups = (1..<match.numberOfRanges).map { index -> String in
                        guard let group = Range(match.range(at: index), in: masked) else { return "" }
                        let lower = masked.distance(from: masked.startIndex, to: group.lowerBound)
                        let upper = masked.distance(from: masked.startIndex, to: group.upperBound)
                        return String(line.code[lower..<upper])
                    }
                    let frames = Self.frames(line.frames, after: masked, code: line.code, upTo: offset, line: line.number)
                    found.append(Occurrence(path: path, line: line.number, frames: frames, conditions: line.conditions, groups: groups))
                }
            }
        }
        return found
    }

    /// A conditional-compilation directive: `#if` or `#elseif` with its condition, `#else` or `#endif`.
    enum Directive: Equatable {
        case `if`(String), elseif(String), `else`, endif
    }

    /// The directive a line's masked code is, if it is one: the word, then whatever follows it — after a
    /// space, a tab or a parenthesis (`#if(DEBUG)`, `#elseif(os(macOS))`) — as its condition.
    static func directive(_ masked: String) -> Directive? {
        let trimmed = masked.trimmingCharacters(in: .whitespaces)
        if let found = match(#"^#(if|elseif)\b\s*(.*)$"#, in: trimmed) {
            let condition = found[2].trimmingCharacters(in: .whitespaces)
            return found[1] == "if" ? .if(condition) : .elseif(condition)
        }
        return match(#"^#(else|endif)\b"#, in: trimmed).map { $0[1] == "else" ? .else : .endif }
    }

    /// Each line of `text` with the frames and `#if` conditions open at its start. An `#elseif` or
    /// `#else` branch starts again from the frames its `#if` opened with, so two branches that each open
    /// a brace count it once; it sits under what the branches before it leave: an `#elseif`'s condition
    /// is theirs negated and its own (`!(PERSONAL_BUILD) && os(macOS)`), an `#else` is theirs, marked
    /// (`PERSONAL_BUILD`'s `#else`).
    private static func scan(_ text: String) -> [Line] {
        var state = LexState()
        var frames: [Frame] = [], snapshots: [[Frame]] = [], branches: [[String]] = []
        var conditions: [(condition: String, inElse: Bool)] = []
        var lines: [Line] = []
        for (index, raw) in text.components(separatedBy: "\n").enumerated() {
            let (code, masked) = lex(raw, &state)
            lines.append(Line(number: index + 1, code: code, masked: masked, frames: frames, conditions: conditions))
            let directive = Self.directive(masked)
            if case .if(let condition)? = directive {
                conditions.append((condition, false))
                branches.append([condition])
                snapshots.append(frames)
            } else if case .elseif(let condition)? = directive, let opened = snapshots.last {
                let earlier = branches[branches.count - 1]
                conditions[conditions.count - 1] = ((earlier.map { "!(\($0))" } + [condition]).joined(separator: " && "), false)
                branches[branches.count - 1].append(condition)
                frames = opened
            } else if directive == .else, let opened = snapshots.last {
                conditions[conditions.count - 1] = (branches[branches.count - 1].joined(separator: " || "), true)
                frames = opened
            } else if directive == .endif, !snapshots.isEmpty {
                conditions.removeLast()
                branches.removeLast()
                snapshots.removeLast()
            } else {
                frames = Self.frames(frames, after: masked, code: code, upTo: code.count, line: index + 1)
            }
        }
        return lines
    }

    /// `frames` after the braces in `masked` before `offset`: each `{` opens a frame, headed by the code
    /// before it on its line, each `}` closes the last.
    private static func frames(_ frames: [Frame], after masked: String, code: [Character], upTo offset: Int, line: Int) -> [Frame] {
        var frames = frames
        for (index, character) in masked.enumerated() where index < offset {
            if character == "{" {
                let head = String(code[..<index]).trimmingCharacters(in: .whitespaces)
                let tail = String(code[(index + 1)...]).trimmingCharacters(in: .whitespaces)
                frames.append(Frame(line: line, head: head, tail: tail))
            } else if character == "}", !frames.isEmpty {
                frames.removeLast()
            }
        }
        return frames
    }

    /// How the lexer stands at a line's start: how deep in block comments (Swift's nest), and, inside a
    /// multi-line string, how many `#` its delimiters carry.
    private struct LexState {
        var commentDepth = 0
        var multilineHashes: Int?
    }

    /// A line's code without its comments, and the same with every string's contents blanked, as the
    /// architecture checks lex it: a string is `"…"`, `"""…"""` across lines, or a raw one, `#"…"#` or
    /// `#"""…"""#`, which only its quote followed by as many `#` closes; an escape (`\` in a plain
    /// string, `\#` in a raw one) closes none, and a `//` or `/*` inside one starts no comment.
    private static func lex(_ line: String, _ state: inout LexState) -> (code: [Character], masked: String) {
        let characters = Array(line)
        var code: [Character] = [], masked: [Character] = []
        var index = 0, singleLineHashes: Int?
        func keep(_ count: Int, blank: Bool) {
            for character in characters[index..<min(index + count, characters.count)] {
                code.append(character)
                masked.append(blank ? " " : character)
            }
            index += count
        }
        func hashes(from start: Int) -> Int {
            var end = start
            while end < characters.count, characters[end] == "#" { end += 1 }
            return end - start
        }
        func quotes(at start: Int, _ count: Int) -> Bool {
            start + count <= characters.count && characters[start..<(start + count)].allSatisfy { $0 == "\"" }
        }
        /// Inside a string whose delimiter is `quoteCount` quotes and `hashCount` `#`: whether it closes at
        /// `index`, else how long the escape or character there is.
        func step(quoteCount: Int, hashCount: Int) -> (closes: Bool, length: Int) {
            if quotes(at: index, quoteCount), hashes(from: index + quoteCount) >= hashCount { return (true, quoteCount + hashCount) }
            if characters[index] == "\\", hashes(from: index + 1) >= hashCount { return (false, hashCount + 2) }
            return (false, 1)
        }
        while index < characters.count {
            let character = characters[index], next = index + 1 < characters.count ? characters[index + 1] : nil
            if state.commentDepth > 0 {
                if character == "/", next == "*" {
                    state.commentDepth += 1
                    index += 2
                } else if character == "*", next == "/" {
                    state.commentDepth -= 1
                    index += 2
                } else {
                    index += 1
                }
            } else if let hashCount = state.multilineHashes {
                let (closes, length) = step(quoteCount: 3, hashCount: hashCount)
                if closes { state.multilineHashes = nil }
                keep(length, blank: !closes)
            } else if let hashCount = singleLineHashes {
                let (closes, length) = step(quoteCount: 1, hashCount: hashCount)
                if closes { singleLineHashes = nil }
                keep(length, blank: !closes)
            } else if character == "/", next == "/" {
                break
            } else if character == "/", next == "*" {
                state.commentDepth = 1
                index += 2
            } else if character == "#" || character == "\"", case let hashCount = hashes(from: index), quotes(at: index + hashCount, 1) {
                if quotes(at: index + hashCount, 3) {
                    state.multilineHashes = hashCount
                    keep(hashCount + 3, blank: false)
                } else {
                    singleLineHashes = hashCount
                    keep(hashCount + 1, blank: false)
                }
            } else {
                keep(1, blank: false)
            }
        }
        return (code, String(masked))
    }

    /// The patterns compiled so far: the resolver matches the same few thousands of times. `NSCache` is
    /// safe to share across threads, which the suites' parallel tests do.
    nonisolated(unsafe) private static let compiled = NSCache<NSString, NSRegularExpression>()

    /// `pattern` compiled, once.
    static func regex(_ pattern: String) -> NSRegularExpression? {
        if let regex = compiled.object(forKey: pattern as NSString) { return regex }
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        compiled.setObject(regex, forKey: pattern as NSString)
        return regex
    }

    /// The first match of `pattern` in `text`: the whole match, then each group ("" for one that took no part).
    static func match(_ pattern: String, in text: String) -> [String]? {
        guard let regex = regex(pattern),
              let found = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<found.numberOfRanges).map { Range(found.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    // MARK: The library's places

    /// The library's places as `LibraryPlace` gives them: each one's shortcut, in its `shortcut`'s order,
    /// and the sidebar section it sits under.
    var libraryPlaces: [(place: String, shortcut: String, section: String)] {
        guard let file = files.first(where: { $0.path.hasSuffix("presentation/library/Models/LibraryPlace.swift") }) else { return [] }
        func body(_ declaration: String) -> String {
            file.text.components(separatedBy: declaration).dropFirst().first?.components(separatedBy: "\n    }").first ?? ""
        }
        var sections: [String: String] = [:]
        for line in body("public var section: Section {").components(separatedBy: "\n") {
            guard let row = Self.match(#"case ((?:\.\w+,?\s*)+): \.(\w+)"#, in: line) else { continue }
            for place in row[1].components(separatedBy: ",") { sections[place.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: ["."])] = row[2] }
        }
        return body("public var shortcut: Shortcut {").components(separatedBy: "\n").compactMap { line in
            Self.match(#"case \.(\w+): \.(\w+)"#, in: line).map { (place: $0[1], shortcut: $0[2], section: sections[$0[1]] ?? "") }
        }
    }

    // MARK: The menus

    /// The macOS app's file, whose `.commands { }` puts the command blocks in the menu bar.
    static let appPath = "apps/macos/Sources/iStationApp.swift"

    /// An `#if` condition a binding sits under, and where: on its own line or on a line it went through.
    struct Condition {
        let condition: String
        let inElse: Bool
        let at: String
    }

    /// A binding of one of the list's shortcuts: the name it binds, where it lands in the menus, where it
    /// is written (and the menu-item view's instantiation it went through, if any), and the `#if`
    /// conditions it sits under — its own, and those of each instantiation and `.commands` installation it
    /// went through.
    struct Binding {
        let name: String
        let place: Place
        let location: String
        let conditions: [Condition]

        /// Whether a build compiles it, as far as `PERSONAL_BUILD` decides: one under an active frame that
        /// holds only in a personal build only in one, one in `#if PERSONAL_BUILD`'s `#else` (parentheses
        /// allowed) only in another. `DEBUG` and every other condition are taken to hold: the checks on
        /// them are the conditions' own.
        func isCompiled(inPersonalBuild personal: Bool) -> Bool {
            !conditions.contains { frame in
                frame.inElse ? personal && MenuSource.isPersonalBuild(frame.condition) : !personal && MenuSource.isPersonalOnly(frame.condition)
            }
        }

        /// Whether it sits under an active frame that holds only in a personal build.
        var isPersonalOnly: Bool {
            conditions.contains { !$0.inElse && MenuSource.isPersonalOnly($0.condition) }
        }
    }

    /// Where a binding lands in the menus.
    enum Place: Equatable {
        /// In a command block the app's menu bar holds: its head, and the list's menu the block's items
        /// are in, if any.
        case block(String, Shortcut.Menu?)
        /// In a command block the macOS app's `.commands { }` doesn't install: its head, and the
        /// `Commands` type it sits in, if any.
        case uninstalled(String, String?)
        /// In no menu's command block.
        case nowhere
    }

    /// Where an occurrence lands in the menus, and what it went through to get there.
    struct Landing {
        let place: Place
        /// The menu-item view's instantiation it went through, if any, whose first argument names its
        /// library place.
        let site: Occurrence?
        /// Every occurrence it went through: the menu-item views' instantiations, innermost first, and the
        /// app's `.commands` site that installs the `Commands` type holding its block.
        let through: [Occurrence]
    }

    /// Whether an `#if` or `#elseif` condition holds only in a personal build: `PERSONAL_BUILD` alone, or
    /// an `&&` with it, parentheses allowed, as the architecture checks read it; any `||` or `!` holds in
    /// a release build too.
    static func isPersonalOnly(_ condition: String) -> Bool {
        guard !condition.contains("||"), !condition.contains("!") else { return false }
        let terms = condition.replacingOccurrences(of: "(", with: " ").replacingOccurrences(of: ")", with: " ")
            .components(separatedBy: "&&").map { $0.trimmingCharacters(in: .whitespaces) }
        return terms.contains("PERSONAL_BUILD")
    }

    /// Whether an `#if` condition is `PERSONAL_BUILD` alone, parentheses allowed.
    static func isPersonalBuild(_ condition: String) -> Bool {
        condition.filter { $0 != "(" && $0 != ")" && !$0.isWhitespace } == "PERSONAL_BUILD"
    }

    /// Whether an `#if` condition names one of the conditions a routine or configuration decides —
    /// `PERSONAL_BUILD` or `DEBUG` — so its frame, or its `#else`, leaves one build without what it holds.
    static func namesABuild(_ condition: String) -> Bool {
        match(#"\b(?:PERSONAL_BUILD|DEBUG)\b"#, in: condition) != nil
    }

    /// The menu each of SwiftUI's command group placements sits in, as the system's menu bar has them —
    /// the app menu's, File's, Edit's, View's and Help's; the Window and Format menus' are none of the
    /// list's menus.
    static let placementMenus: [String: Shortcut.Menu] = [
        "appInfo": .app, "appSettings": .app, "systemServices": .app, "appVisibility": .app, "appTermination": .app,
        "newItem": .file, "saveItem": .file, "importExport": .file, "printItem": .file,
        "undoRedo": .edit, "pasteboard": .edit, "textEditing": .edit,
        "toolbar": .view, "sidebar": .view,
        "help": .help,
    ]

    /// The command block a brace's head opens, and the list's menu its items are in: a `CommandMenu` by
    /// its title, the list's (`Shortcut.Menu.game.title`) or written out; a `CommandGroup` by its
    /// placement. Nil for a head that opens no command block.
    static func block(_ head: String) -> (head: String, menu: Shortcut.Menu?)? {
        if let menu = match(#"\bCommandMenu\s*\(\s*([^)]*?)\s*\)"#, in: head) {
            if let name = match(#"^Shortcut\.Menu\.(\w+)\.title$"#, in: menu[1])?[1] { return (menu[0], Shortcut.Menu(rawValue: name)) }
            if let title = match(#"^"([^"]*)"$"#, in: menu[1])?[1] { return (menu[0], Shortcut.Menu.allCases.first { $0.title == title }) }
            return (menu[0], nil)
        }
        if let group = match(#"\bCommandGroup\s*\(\s*(?:before|after|replacing)\s*:\s*\.(\w+)\s*\)"#, in: head) {
            return (group[0], placementMenus[group[1]])
        }
        return match(#"\bCommandGroup\s*\([^)]*\)"#, in: head).map { ($0[0], nil) }
    }

    /// The type a brace's head declares (`struct LibraryMenuItem: View`), if it declares one.
    static func declaredType(_ head: String) -> String? {
        match(#"\b(?:struct|class|enum|actor)\s+(\w+)"#, in: head)?[1]
    }

    /// The `Commands` types the files declare.
    var commandsTypes: Set<String> {
        Set(occurrences(of: #"\bstruct\s+(\w+)\s*(?:<[^{]*>)?\s*:[^{]*\bCommands\b"#, onLinesContaining: "Commands").map { $0.groups[0] })
    }

    /// The command block each `Commands` type puts what its trailing closure gives it in: the one block
    /// holding a stored view on a line of its own (`leading` in `PlayerCommands`' Game menu,
    /// `consoleItems` in `BIOSCommands`' Console menu). A type with no such line, or more than one, has none.
    func slots(of types: Set<String>) -> [String: (head: String, menu: Shortcut.Menu?)] {
        var slots: [String: [(head: String, menu: Shortcut.Menu?)]] = [:]
        for line in occurrences(of: #"^\s*\w+\s*$"#) {
            guard let type = line.frames.compactMap({ Self.declaredType($0.head) }).last, types.contains(type),
                  let block = line.frames.reversed().lazy.compactMap({ Self.block($0.head) }).first else { continue }
            slots[type, default: []].append(block)
        }
        return slots.compactMapValues { $0.count == 1 ? $0[0] : nil }
    }

    /// Whether frames `outer`, around something in the file at `path`, put it in the macOS app's
    /// `.commands { }` itself.
    static func isInTheAppsCommands(_ path: String, _ outer: ArraySlice<Frame>) -> Bool {
        path == appPath && outer.contains { $0.head.hasSuffix(".commands") }
    }

    /// The places the macOS app installs the `Commands` type `type`: each instantiation of it inside the
    /// app's `.commands { }`. One written anywhere else — another type's body, a preview — puts nothing
    /// in the menu bar.
    func installations(of type: String) -> [Occurrence] {
        occurrences(of: #"(?<![\w.])"# + type + #"\s*(?:<[^>]*>)?\s*[({]"#, onLinesContaining: type)
            .filter { Self.isInTheAppsCommands($0.path, $0.frames[...]) }
    }

    /// The ways `type` is made that build its kind's case `name` (`.place(…)` in `LibraryMenuItem`): each
    /// static func, var or let, or `init`, the type declares whose body names the case with a leading dot
    /// or a type before it. Nil when the case is named somewhere this can't attribute to one — a stored
    /// property's value, or a member whose signature spans lines, so its brace's line doesn't name it —
    /// or found nowhere, and the caller takes every way the type is made instead.
    func makers(of type: String, building name: String) -> Set<String>? {
        var makers: Set<String> = []
        for occurrence in occurrences(of: #"(?:(?<![\w)\]?!])\.|\b[A-Z]\w*\.)\s*"# + name + #"\b"#, onLinesContaining: name) {
            guard let index = occurrence.frames.lastIndex(where: { Self.declaredType($0.head) == type }) else { continue }
            guard index + 1 < occurrence.frames.count else { return nil }
            let member = occurrence.frames[index + 1].head
            if let maker = Self.match(#"\bstatic\s+(?:func|var|let)\s+(\w+)"#, in: member)?[1] {
                makers.insert(maker)
            } else if Self.match(#"(?<![\w.])init\s*[?!]?\s*[(<]"#, in: member) != nil {
                makers.insert("init")
            } else if Self.match(#"\b(?:var|func|enum|struct|class|case)\b"#, in: member) == nil {
                return nil
            }
        }
        return makers.isEmpty ? nil : makers
    }

    /// The static members `type` declares, in its body or an extension of it, that say on their line
    /// they give something other than the type (`MainWindow.playerShows(player:library:) -> Bool`): a call
    /// to one makes no view. One whose line doesn't say, as `-> some View`, isn't among them.
    func nonMakers(of type: String) -> Set<String> {
        let declared = occurrences(of: #"\bstatic\s+(?:func\s+(\w+)\b[^{]*->|(?:var|let)\s+(\w+)\s*:)\s*([\w.]+)\s*[?!]?\s*(?:\{|=|$)"#, onLinesContaining: "static")
        return Set(declared.compactMap { member in
            guard let owner = member.frames.last.flatMap({ Self.declaredType($0.head) ?? Self.match(#"\bextension\s+(\w+)"#, in: $0.head)?[1] }),
                  owner == type, member.groups[2] != type, member.groups[2] != "Self" else { return nil }
            return member.groups[0].isEmpty ? member.groups[1] : member.groups[0]
        })
    }

    /// The places a menu-item view is made outside itself, each with its first argument as its last
    /// group: by each of `makers` (a static member, or `init`) if any are named, else by any of its
    /// initializers or static members but its `nonMakers(of:)`.
    func sites(of type: String, makers: Set<String>?) -> [Occurrence] {
        let outside = { (site: Occurrence) in !site.frames.contains { Self.declaredType($0.head) == type } }
        guard let makers else {
            let excluded = nonMakers(of: type)
            return occurrences(of: #"(?<![\w.])"# + type + #"(?:\s*\.\s*(\w+))?\s*\(\s*([^,)]*)"#, onLinesContaining: type)
                .filter { outside($0) && !excluded.contains($0.groups[0]) }
        }
        return makers.sorted().flatMap { maker in
            let made = maker == "init"
                ? #"(?<![\w.])"# + type + #"\s*(?:\.\s*init\s*)?\(\s*([^,)]*)"#
                : #"(?<![\w.])"# + type + #"\s*\.\s*"# + maker + #"\b\s*(?:\(\s*([^,)]*))?"#
            return occurrences(of: made, onLinesContaining: type).filter(outside)
        }
    }

    /// The case of the menu-item view's kind that `occurrence` sits under, inside the type declared at
    /// `declaration`: the `case .name` above it (`case .place(let place):` in `LibraryMenuItem`'s body).
    func kindCase(of occurrence: Occurrence, declaredAt declaration: Int) -> String? {
        guard let file = lines.first(where: { $0.path == occurrence.path })?.lines, declaration < occurrence.line else { return nil }
        return file[declaration..<(occurrence.line - 1)].reversed().lazy.compactMap { Self.match(#"^\s*case\s+\.(\w+)"#, in: $0.masked)?[1] }.first
    }

    /// Where `occurrence` lands in the menus, once for each place it is made and each place its block is
    /// installed, with what it went through: the innermost command block around it, in the app's
    /// `.commands { }` itself or in a `Commands` type, once per installation of that type there (none: it
    /// isn't in the menu bar); the block a `Commands` type puts its trailing closure in, written in the
    /// app's `.commands { }`; or, inside a view of its own, wherever that view is made — nowhere in a
    /// `Commands` type's body outside a block, in an extension's function, or in a view no menu makes. A
    /// preview is no place.
    func places(of occurrence: Occurrence, commands: Set<String>, slots: [String: (head: String, menu: Shortcut.Menu?)], depth: Int = 0) -> [Landing] {
        for (index, frame) in occurrence.frames.enumerated().reversed() {
            let outer = occurrence.frames[..<index]
            if frame.head.hasPrefix("#Preview") { return [] }
            if let block = Self.block(frame.head) {
                if Self.isInTheAppsCommands(occurrence.path, outer) { return [Landing(place: .block(block.head, block.menu), site: nil, through: [])] }
                guard let type = outer.compactMap({ Self.declaredType($0.head) }).last, commands.contains(type) else {
                    return [Landing(place: .uninstalled(block.head, nil), site: nil, through: [])]
                }
                let installed = installations(of: type)
                return installed.isEmpty
                    ? [Landing(place: .uninstalled(block.head, type), site: nil, through: [])]
                    : installed.map { Landing(place: .block(block.head, block.menu), site: nil, through: [$0]) }
            }
            if let type = commands.first(where: { Self.match(#"(?<![\w.])"# + $0 + #"\s*(?:\(.*\))?\s*$"#, in: frame.head) != nil }), let slot = slots[type] {
                let place: Place = Self.isInTheAppsCommands(occurrence.path, outer) ? .block(slot.head, slot.menu) : .uninstalled(slot.head, type)
                return [Landing(place: place, site: nil, through: [])]
            }
            if let type = Self.declaredType(frame.head) {
                guard !commands.contains(type), depth < 4 else { return [Landing(place: .nowhere, site: nil, through: [])] }
                let sites = sites(of: type, makers: kindCase(of: occurrence, declaredAt: frame.line).flatMap { makers(of: type, building: $0) })
                let landings = sites.flatMap { site in
                    places(of: site, commands: commands, slots: slots, depth: depth + 1).map { Landing(place: $0.place, site: site, through: [site] + $0.through) }
                }
                return sites.isEmpty ? [Landing(place: .nowhere, site: nil, through: [])] : landings
            }
            if Self.match(#"\bextension\s+\w+"#, in: frame.head) != nil { return [Landing(place: .nowhere, site: nil, through: [])] }
        }
        return [Landing(place: .nowhere, site: nil, through: [])]
    }

    /// The library places a menu item is made for, from its instantiation's first argument: one written
    /// out (`.bios`), or the `ForEach` that binds it (`LibraryPlace.Section.library.places`,
    /// `LibraryPlace.allCases`, or an array of places). Nil for one this can't follow — among them a
    /// place a branch (`if`, `switch`, `guard`, a loop) between the `ForEach` and the item may leave out.
    func libraryPlaces(at site: Occurrence) -> [String]? {
        let argument = (site.groups.last ?? "").trimmingCharacters(in: .whitespaces)
        if let place = Self.match(#"^(?:LibraryPlace)?\.(\w+)$"#, in: argument)?[1] { return [place] }
        guard let index = site.frames.lastIndex(where: { Self.match(#"^(\w+)\s+in\b"#, in: $0.tail)?[1] == argument }),
              let sequence = Self.match(#"\bForEach\s*\((.+)\)\s*$"#, in: site.frames[index].head)?[1],
              !site.frames[(index + 1)...].contains(where: { Self.match(#"^(?:\}\s*)?(?:if|else|switch|case|default|guard|for|while|repeat)\b"#, in: $0.head) != nil })
        else { return nil }
        if let section = Self.match(#"^LibraryPlace\.Section\.(\w+)\.places$"#, in: sequence)?[1] {
            return libraryPlaces.filter { $0.section == section }.map(\.place)
        }
        if sequence == "LibraryPlace.allCases" { return libraryPlaces.map(\.place) }
        if sequence.hasPrefix("[") { return sequence.components(separatedBy: ",").compactMap { Self.match(#"\.(\w+)\s*\]?$"#, in: $0)?[1] } }
        return nil
    }

    /// Every binding the files write, once for each place it lands in the menus: each `.shortcut(…)`, and
    /// each shortcut worked out from the list (`Shortcut.name.keyboardShortcut`, which a component
    /// passes to `.keyboardShortcut(…)`), the list's type module-qualified or not
    /// (`PresentationStyles.Shortcut.name`); a menu-item view's once per instantiation outside a preview,
    /// `place.shortcut` once per library place it is made for, the place's shortcut as
    /// `LibraryPlace.shortcut` gives it. An argument that is none of these — a call, as
    /// `.shortcut(Self.key())` — names no shortcut, so the check fails on it rather than leave it unseen.
    func bindings() -> [Binding] {
        let commands = commandsTypes, slots = slots(of: commands)
        let written = occurrences(of: #"\.shortcut\(((?:[^()]|\([^()]*\))*)\)"#, onLinesContaining: ".shortcut(")
            + occurrences(of: #"(?<![\w])((?:\w+\s*\.\s*)?Shortcut\s*\.\s*\w+)\s*\.\s*keyboardShortcut\b"#, onLinesContaining: "keyboardShortcut")
        var bindings: [Binding] = []
        for binding in written.sorted(by: { ($0.path, $0.line) < ($1.path, $1.line) }) {
            let argument = binding.groups[0].trimmingCharacters(in: .whitespaces)
            for landing in places(of: binding, commands: commands, slots: slots) {
                let location = binding.location + (landing.site.map { " through \($0.location)" } ?? "")
                let conditions = ([binding] + landing.through).flatMap { occurrence in
                    occurrence.conditions.map { Condition(condition: $0.condition, inElse: $0.inElse, at: occurrence.location) }
                }
                if let name = Self.match(#"^(?:(?:\w+\s*\.\s*)?Shortcut)?\s*\.\s*(\w+)$"#, in: argument)?[1] {
                    bindings.append(Binding(name: name, place: landing.place, location: location, conditions: conditions))
                } else if argument == "place.shortcut", let site = landing.site, let madeFor = libraryPlaces(at: site) {
                    let known = libraryPlaces
                    for libraryPlace in madeFor {
                        let name = known.first { $0.place == libraryPlace }?.shortcut ?? "?" + libraryPlace
                        bindings.append(Binding(name: name, place: landing.place, location: location, conditions: conditions))
                    }
                } else {
                    bindings.append(Binding(name: "?" + argument, place: landing.place, location: location, conditions: conditions))
                }
            }
        }
        return bindings
    }

    /// What breaks the menus' bindings of `shortcuts` in a build, personal or not: a binding that names
    /// no shortcut; a menu item the build has bound other than once, or anywhere but in a command block
    /// of the menu its kind names that the macOS app's `.commands { }` installs; one of the app's own
    /// menu items bound only under an `#if` on `DEBUG` or `PERSONAL_BUILD` (or in its `#else`), which
    /// leaves the other build without it; a personal build's own bound outside `#if PERSONAL_BUILD`; the
    /// system's own item bound; and a shortcut the build doesn't have bound at all. A binding under
    /// `#if PERSONAL_BUILD` counts only in a personal build, one in its `#else` only in another.
    func violations(of shortcuts: [Shortcut], inPersonalBuild personal: Bool = Shortcut.isPersonalBuild) -> [String] {
        let bindings = bindings()
        var violations: [String] = []
        for unknown in bindings where !shortcuts.contains(where: { $0.id == unknown.name }) {
            violations.append("\(unknown.location) binds \(unknown.name), which names no shortcut: bind .shortcut(.name)")
        }
        for shortcut in shortcuts {
            let written = bindings.filter { $0.name == shortcut.id }
            let bound = written.filter { $0.isCompiled(inPersonalBuild: personal) }
            let available = shortcut.isAvailable(inPersonalBuild: personal)
            switch shortcut.kind {
            case .menuItem(let menu) where available:
                if bound.count != 1 {
                    violations.append("\(shortcut.label) (\(shortcut.glyphs)) is bound \(bound.count) times in the menus")
                }
                for binding in bound {
                    switch binding.place {
                    case .block(_, menu):
                        break
                    case .block(let head, _):
                        violations.append("\(shortcut.label) (\(shortcut.glyphs)) is bound in \(head) at \(binding.location), not in the \(menu.title) menu")
                    case .uninstalled(let head, let type):
                        violations.append("\(shortcut.label) (\(shortcut.glyphs)) is bound in \(head) at \(binding.location), in \(type ?? "no Commands type"), which the macOS app's .commands doesn't install")
                    case .nowhere:
                        violations.append("\(shortcut.label) (\(shortcut.glyphs)) is bound at \(binding.location), outside any menu's command block")
                    }
                }
            case .systemMenuItem:
                if !written.isEmpty { violations.append("\(shortcut.label) is the system's item, which the app doesn't bind") }
            case .menuItem, .inContext:
                break
            }
            for binding in written {
                if shortcut.isPersonal {
                    if !binding.isPersonalOnly {
                        violations.append("\(shortcut.label) (\(shortcut.glyphs)) is a personal build's own, bound at \(binding.location) outside #if PERSONAL_BUILD")
                    }
                } else if case .menuItem = shortcut.kind, let frame = binding.conditions.first(where: { Self.namesABuild($0.condition) }) {
                    let at = frame.at == binding.location.components(separatedBy: " through ").first ? "" : " at \(frame.at)"
                    violations.append("\(shortcut.label) (\(shortcut.glyphs)) is bound at \(binding.location) only under #if \(frame.condition)\(frame.inElse ? "'s #else" : "")\(at), so the other build has no such item")
                }
            }
            if !bound.isEmpty, !available {
                violations.append(shortcut.isOn
                    ? "\(shortcut.label) is bound in a build without it: a personal build's own sits under #if PERSONAL_BUILD"
                    : "\(shortcut.label) is bound but off: its item turns it on in the list")
            }
        }
        return violations
    }
}
