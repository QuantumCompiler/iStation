// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import Testing

/// iStation's own laws: nothing in the package or the apps starts a process or loads code
/// (ADR 0022); external code joins only after a licence review, and the repository carries no Sony
/// files (ADR 0013); the package never reaches the real home folder (ADR 0025); release builds
/// carry no tools and no debugging entitlements (ADR 0026); the cores are optimized in every build
/// (ADR 0027).
@Suite("Project rules") struct ProjectRulesTests {
    /// The Swift files the apps are built from: the package's sources and the app targets' own.
    static var shippedFiles: [SourceFile] {
        Repository.swiftFiles(under: "source") + Repository.swiftFiles(under: "apps")
    }

    @Test("Nothing in the package or the apps starts a process or loads code at runtime")
    func nothingSpawnsProcesses() {
        var violations = Violations()
        let spawning = #"\bProcess\s*\(|\bposix_spawn|\bNSTask\b|\bdlopen\s*\(|(?<![.\w])system\s*\("#  // C's system(), not Font.system(…)
        for file in Self.shippedFiles {
            for (number, line) in file.lines.enumerated() where Pattern.matches(spawning, in: line) {
                violations.add("process in a shipped file", "\(file.path):\(number + 1)", line.trimmingCharacters(in: .whitespaces))
            }
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }

    /// Each addition is licence-reviewed first, in ADR 0013's allow-list.
    static let allowedPackages: [String] = []

    @Test("The package links no external code beyond ADR 0013's allow-list")
    func noExternalPackages() {
        var violations = Violations()
        let manifest = Repository.text(Repository.manifest) ?? ""
        for (number, line) in manifest.components(separatedBy: .newlines).enumerated() {
            if line.contains(".binaryTarget(") || line.contains(".systemLibrary(") {
                violations.add("external code", "Package.swift:\(number + 1)", line.trimmingCharacters(in: .whitespaces))
            }
            if line.contains(".package("), !Self.allowedPackages.contains(where: { line.contains($0) }) {
                violations.add("external package", "Package.swift:\(number + 1)", line.trimmingCharacters(in: .whitespaces))
            }
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("The release names the apps' version and ROADMAP's live heading (lib/release/VERSION)")
    func theVersionFollowsTheRelease() {
        var violations = Violations()
        let release = "lib/release/VERSION", config = "lib/src/darwin/apps/Config/Version.xcconfig"
        let roadmap = "lib/documentation/assistant/darwin/ROADMAP.md"
        let version = (Repository.text(Repository.root.appendingPathComponent(release)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !Pattern.matches(#"^\d+\.\d+\.\d+$"#, in: version) {
            violations.add("version", release, "holds \(version.isEmpty ? "nothing" : version), not x.y.z")
        }
        let marketing = Pattern.captures(#"^MARKETING_VERSION = (\S+)$"#, in: Repository.text(Repository.root.appendingPathComponent(config)) ?? "", options: [.anchorsMatchLines]).first?.first ?? nil
        if marketing != version {
            violations.add("version", config, "says MARKETING_VERSION \(marketing ?? "nothing"), the release is \(version) — scripts/build.sh writes it from \(release)")
        }
        let live = Pattern.captures(#"## In progress\s+### v(\d+\.\d+\.\d+)"#, in: Repository.text(Repository.root.appendingPathComponent(roadmap)) ?? "").first?.first ?? nil
        if live != version {
            violations.add("version", roadmap, "names v\(live ?? "nothing") in progress, the release is \(version)")
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("The repository holds no disc images, BIOS or system software")
    func noGameOrFirmwareFiles() {
        var violations = Violations()
        let banned: Set<String> = ["iso", "bin", "img", "cue", "m3u", "chd", "cso", "zso", "gz", "pbp", "ecm", "pup", "rom", "mec", "nvm"]
        let skipped: Set<String> = [".git", ".build", ".swiftpm", "build", "DerivedData", "worktrees"]
        let root = Repository.root.standardizedFileURL
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = enumerator?.nextObject() as? URL {
            if skipped.contains(url.lastPathComponent) {
                enumerator?.skipDescendants()
                continue
            }
            if banned.contains(url.pathExtension.lowercased()) {
                violations.add("game or firmware file", String(url.standardizedFileURL.path.dropFirst(root.path.count + 1)), "users supply their own (SPEC non-goals)")
            }
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("Neither the package nor its tests reach the real home folder")
    func noRealHome() {
        let files = Repository.swiftFiles(under: "source") + Repository.swiftFiles(under: "tests").filter { !$0.path.hasPrefix("tests/architecture/") }
        let violations = Self.realHomeViolations(in: files)
        #expect(violations.isEmpty, "\(violations.report)")
    }

    /// The ways to the real home folder or a folder in it: Foundation's home-folder calls
    /// (`homeDirectoryForCurrentUser`, `NSHomeDirectory…`), `URL`'s and `FileManager`'s home directories
    /// (`.homeDirectory`), the system's folder lookups (`url(for:…)`, `urls(for:…)`,
    /// `NSSearchPathForDirectoriesInDomains`) and the folders they and `URL` name (Application Support,
    /// Documents, Library, Desktop, Downloads, Caches, Movies, Music, Pictures, Public, the Trash, the
    /// user and application folders, autosaved information), the account database (`getpwuid`,
    /// `getpwnam`), the `HOME` variable (`environment["HOME"]`, `getenv("HOME")`), and a `~` expanded
    /// (`expandingTildeInPath`, and `standardizingPath`, which expands one and is named outright, since a
    /// line can't tell whether its path starts with `~`). The temporary folder stays allowed. Only the
    /// apps' targets, which this check doesn't read, may take them.
    static let realHome = #"homeDirectoryForCurrentUser|NSHomeDirectory|applicationSupportDirectory|\burls?\(\s*for\s*:|NSSearchPathForDirectoriesInDomains|\.(documents?|library|desktop|downloads|caches|movies|music|pictures|sharedPublic|trash|user|application|autosavedInformation)Directory\b|\.homeDirectory\b|getpwuid|getpwnam|environment\[\s*"HOME"\s*\]|getenv\(\s*"HOME"\s*\)|expandingTildeInPath|standardizingPath"#

    /// Every line of `files` that reaches for the real home folder (`realHome`).
    static func realHomeViolations(in files: [SourceFile]) -> Violations {
        var violations = Violations()
        for file in files {
            for (number, line) in file.lines.enumerated() where Pattern.matches(realHome, in: line) {
                violations.add("real home in the package", "\(file.path):\(number + 1)", line.trimmingCharacters(in: .whitespaces))
            }
        }
        return violations
    }

    @Test("The home check fails on each way to the real home folder")
    func theHomeCheckCatchesItsViolations() {
        let planted = SourceFile(path: "source/presentation/tools/Debug/Models/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            let a = FileManager.default.homeDirectoryForCurrentUser
            let b = NSHomeDirectory()
            let c = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            let d = URL.homeDirectory
            let e: URL = .homeDirectory
            let f = FileManager.default.homeDirectory(forUser: "you")
            let g = getpwuid(getuid())
            let h = getpwnam("you")
            let i = ProcessInfo.processInfo.environment["HOME"]
            let j = ("~/Traces" as NSString).expandingTildeInPath
            let k = NSHomeDirectoryForUser("you")
            let l = String(cString: getenv("HOME"))
            let m = try FileManager.default.url(for: directory, in: .userDomainMask, appropriateFor: nil, create: false)
            let n = try fileManager.urls(for: directory, in: .userDomainMask)
            let o = URL.documentsDirectory
            let p = URL.libraryDirectory
            let q = URL.desktopDirectory
            let r = URL.downloadsDirectory
            let s: URL = .cachesDirectory
            let t = FileManager.default.urls(for: .documentDirectory, in: .allDomainsMask)
            let u = NSSearchPathForDirectoriesInDomains(directory, .userDomainMask, true)
            let v = ("~/Traces" as NSString).standardizingPath
            let w = (folder as NSString).standardizingPath // "~/Traces" held in a variable
            let home: URL? = nil // a home handed in, as everything in the package takes it
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let alsoScratch = URL.temporaryDirectory
            let resource = Bundle.module.url(forResource: "acknowledgements", withExtension: "json")
            let same = url.resolvingSymlinksInPath().standardized
            """)
        let flagged = Self.realHomeViolations(in: [planted]).lines.compactMap { Pattern.captures(#"Planted\.swift:(\d+):"#, in: $0).first?.first ?? nil }
        #expect(flagged == (2...24).map(String.init), "\(Self.realHomeViolations(in: [planted]).report)")
    }

    /// Modules that exist only in personal builds: their imports sit under `#if PERSONAL_BUILD`. TraceKit,
    /// and since 5f the Tools pane's module, every file of which sits under the guard.
    static let toolModules: Set<String> = ["DataTracing", "PresentationTools"]

    /// The personal-only symbols: the core's debug snapshot and tracing console (v0.1.0 item 6a) and its
    /// VRAM snapshot (6b), the session's recording run (5f), Settings' Personal tab and its two options
    /// (5e), the Tools pane's public names (5f), and what 5f wired them in with (`personalIntegrationSymbols`).
    /// A shipped file names them only under `#if PERSONAL_BUILD`, as their modules declare them there, so a
    /// release build, which CI doesn't compile, can't be broken by a use a personal build compiles.
    static let personalOnlySymbols = [
        "PS1DebugSnapshot", "PS1TracingConsole", "debugSnapshot", "vramSnapshot",
        "ConsoleRecording", "ConsoleRecorder", "RecordingConsole",
        "PersonalSettingsView", "showsDebugDrawer", "showDebugDrawer", "keepsBIOSPutchar", "keepBIOSPutchar",
        "ToolsView", "ToolsViewModel", "TraceRecorderViewModel", "TraceCompareViewModel", "TraceBIOS", "TraceOptions",
        "TraceReport", "TraceStep", "TraceComparison", "ConsoleValue", "ConsoleValuesGrid", "traceRecording", "VRAMViewModel", "ToolsVRAMView",
    ] + personalIntegrationSymbols

    /// What 5f wired the Tools pane in with, personal-only like the pane: the library's Tools place's
    /// subtitle, the player's debug drawer and its menu item and button, the Tools menu's Record a Trace…,
    /// Settings › Personal's trace folder (the folder chosen and the one its bookmark leads to included),
    /// and the macOS app's own — the Tools pane it holds and hands the main window (`personalTools`), the
    /// power-on that keeps the BIOS's putchar output as Settings says, and the Traces folder, home and
    /// BIOS it hands the recorder.
    static let personalIntegrationSymbols = [
        "personalBuildOnly",
        "isShowingDebugDrawer", "toggleDebugDrawer", "canToggleDebugDrawer", "opensDebugDrawer", "playerDebugDrawer",
        "DebugDrawerMenuItem", "PlayerDebugDrawerButton",
        "RecordTraceMenuItem",
        "traceFolder", "isChoosingTraceFolder", "chooseTraceFolder", "useTraceFolder", "traceFolderToShow", "traceFolderShown",
        "defaultTraceFolder", "onTraceFolderChange", "chosenTraceFolder", "keptTraceFolder", "makeTraceFolder",
        "personalTools", "PutcharPowerOn", "tracesFolder", "tracesHome", "traceBIOS",
    ]

    /// Personal-only members whose names are too plain to forbid everywhere, each forbidden only in the
    /// files that can see it: Settings' Personal tab (`SettingsTab.personal`, and its name,
    /// `SettingsText.personal`), in the `settings` module and in a file that imports it. A use there
    /// outside `#if PERSONAL_BUILD` would break only the release build, which CI doesn't compile; a case
    /// declared there outside it (`case tools`, alone or in a list) would put the member in a release
    /// build, and is looked for in the member's own folder.
    static let personalOnlyMembers: [(member: String, module: String, folder: String)] = [
        ("personal", "PresentationSettings", "source/presentation/settings/"),
        // The library's Tools place and its heading (5f): `LibraryPlace.tools`, `Section.personalBuild`.
        ("tools", "PresentationLibrary", "source/presentation/library/"),
        ("personalBuild", "PresentationLibrary", "source/presentation/library/"),
    ]

    /// One line as the rules read it: its code without comments, and the same code with every string's
    /// contents blanked, the two the same length in characters. A key, a directive or a call is looked for
    /// in `masked`, so a string's words are never one; a key's glyph, a personal-only symbol or a key's
    /// argument is read from `code`, strings and all.
    struct CodeLine {
        let code: String
        let masked: String
    }

    /// How the lexer stands at a line's start: how deep in block comments (Swift's nest), and, inside a
    /// multi-line string, how many `#` its delimiters carry.
    struct LexState {
        var commentDepth = 0
        var multilineHashes: Int?
    }

    /// Each of a file's lines as the rules read it (`CodeLine`), lexed as Swift reads them: no comment is
    /// code — `//` to the line's end, doc comments included, and `/* … */`, nested and across lines — so a
    /// comment may name a personal-only symbol or a key's glyph, follow an `#endif` or `#else`, or hold
    /// an `#if` the compiler never sees. A string is `"…"`, `"""…"""` across lines, or a raw one,
    /// `#"…"#` or `#"""…"""#`, which only its quote followed by as many `#` closes; an escape (`\` in a
    /// plain string, `\#` in a raw one) closes none, and a `//` or `/*` inside one starts no comment.
    static func code(of lines: [String]) -> [CodeLine] {
        var state = LexState()
        return lines.map { line in
            let (code, masked) = lex(line, &state)
            return CodeLine(code: String(code), masked: String(masked))
        }
    }

    /// A line's code without its comments, and the same with every string's contents blanked.
    static func lex(_ line: String, _ state: inout LexState) -> (code: [Character], masked: [Character]) {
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
                    if state.commentDepth == 0 {
                        code.append(" ")
                        masked.append(" ")
                    }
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
        return (code, masked)
    }

    /// A conditional-compilation directive: `#if` or `#elseif` with its condition, `#else` or `#endif`.
    enum Directive: Equatable {
        case `if`(String), elseif(String), `else`, endif
    }

    /// The directive a line's masked code is, if it is one: the word, then whatever follows it — after a
    /// space, a tab or a parenthesis (`#if(DEBUG)`, `#elseif(os(macOS))`) — as its condition.
    static func directive(_ masked: String) -> Directive? {
        let trimmed = masked.trimmingCharacters(in: .whitespaces)
        if let found = Pattern.captures(#"^#(if|elseif)\b\s*(.*)$"#, in: trimmed).first, let word = found[0] {
            let condition = (found[1] ?? "").trimmingCharacters(in: .whitespaces)
            return word == "if" ? .if(condition) : .elseif(condition)
        }
        guard let word = Pattern.captures(#"^#(else|endif)\b"#, in: trimmed).first?.first ?? nil else { return nil }
        return word == "else" ? .else : .endif
    }

    /// Each match of `pattern` in `line`'s masked code, its group `group` read back from the code at the
    /// same place: the masked code finds it, so no string's contents do, and the code says what it holds.
    static func captures(_ pattern: String, group: Int, in line: CodeLine) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let masked = line.masked, code = Array(line.code)
        return regex.matches(in: masked, range: NSRange(masked.startIndex..., in: masked)).compactMap { match in
            guard let range = Range(match.range(at: group), in: masked) else { return nil }
            let lower = masked.distance(from: masked.startIndex, to: range.lowerBound)
            let upper = masked.distance(from: masked.startIndex, to: range.upperBound)
            return String(code[lower..<upper])
        }
    }

    /// Whether an `#if` or `#elseif` condition holds only in a personal build: `PERSONAL_BUILD` alone, or
    /// an `&&` conjunction with it as one of its terms, parentheses allowed. Any `||` or `!` counts as
    /// unguarded — `PERSONAL_BUILD || os(macOS)` and `!(PERSONAL_BUILD)` hold in a release build — and so
    /// does a negation of another term, which a nested `#if` writes instead.
    static func isPersonalOnly(_ condition: String) -> Bool {
        guard !condition.contains("||"), !condition.contains("!") else { return false }
        let terms = condition.replacingOccurrences(of: "(", with: " ").replacingOccurrences(of: ")", with: " ")
            .components(separatedBy: "&&").map { $0.trimmingCharacters(in: .whitespaces) }
        return terms.contains("PERSONAL_BUILD")
    }

    /// What breaks the personal-only rule in `files`: a tool module imported, or one of the core's
    /// personal-only symbols named, outside an active frame whose condition `isPersonalOnly` (that
    /// frame's `#else` is a release build, and an `#elseif` branch is its own condition's), and a debug
    /// view that does not sit wholly inside `#if PERSONAL_BUILD` (`debugViewGuardViolation`). Directives
    /// are read from the code with strings blanked, so an `#if` inside a string opens no frame; the
    /// symbols from the code with strings kept, so a string that names one counts.
    static func personalOnlyViolations(in files: [SourceFile]) -> Violations {
        var violations = Violations()
        let symbols = #"\b("# + personalOnlySymbols.joined(separator: "|") + #")\b"#
        for file in files {
            let imports = file.imports
            let members = Self.personalOnlyMembers.filter { file.path.hasPrefix($0.folder) || imports.contains($0.module) }
            let lines = Self.code(of: file.lines)
            var frames: [(condition: String, inElse: Bool)] = []
            for (number, line) in lines.enumerated() {
                switch Self.directive(line.masked) {
                case .if(let condition):
                    frames.append((condition, false))
                case .elseif(let condition):
                    if !frames.isEmpty { frames[frames.count - 1] = (condition, false) }
                case .else:
                    if !frames.isEmpty { frames[frames.count - 1].inElse = true }
                case .endif:
                    if !frames.isEmpty { frames.removeLast() }
                case nil where !frames.contains(where: { !$0.inElse && Self.isPersonalOnly($0.condition) }):
                    let code = line.code
                    if let imported = SourceFile(path: file.path, text: code).imports.first, Self.toolModules.contains(imported) {
                        violations.add("tool in a release build", "\(file.path):\(number + 1)", "imports \(imported) outside #if PERSONAL_BUILD")
                    }
                    if let symbol = Pattern.captures(symbols, in: code).first?.first ?? nil {
                        violations.add("tool in a release build", "\(file.path):\(number + 1)", "names \(symbol) outside #if PERSONAL_BUILD")
                    }
                    for (member, _, _) in members where Pattern.matches(#"\.\s*"# + member + #"\b"#, in: code) {
                        violations.add("tool in a release build", "\(file.path):\(number + 1)", "names .\(member) outside #if PERSONAL_BUILD")
                    }
                    for (member, _, folder) in members where file.path.hasPrefix(folder)
                        && Pattern.matches(#"\bcase\s+(?:\w+\s*(?:\([^)]*\))?\s*,\s*)*"# + member + #"\b"#, in: line.masked) {
                        violations.add("tool in a release build", "\(file.path):\(number + 1)", "declares case \(member) outside #if PERSONAL_BUILD")
                    }
                case nil:
                    break
                }
            }
            if file.isInside("Debug"), let problem = Self.debugViewGuardViolation(lines) {
                violations.add("tool in a release build", file.path, problem)
            }
        }
        return violations
    }

    /// What keeps a debug view's file from sitting wholly inside `#if PERSONAL_BUILD`
    /// (`wholeFileGuardViolation`): what follows would be in a release build. Nil when it holds.
    static func debugViewGuardViolation(_ lines: [CodeLine]) -> String? {
        wholeFileGuardViolation(lines, condition: "PERSONAL_BUILD", file: "a debug view")
    }

    /// What keeps a file from sitting wholly inside `#if <condition>`: its first line of code not that
    /// `#if` — its condition written as `condition` is, runs of spaces read as one — or the frame it opens
    /// turning to `#elseif` or `#else`, or closing, before the file's last line of code: either leaves what
    /// follows outside the guard. `file` names the kind of file in the message. Nil when it holds.
    static func wholeFileGuardViolation(_ lines: [CodeLine], condition: String, file: String) -> String? {
        let code = lines.enumerated().filter { !$0.element.masked.trimmingCharacters(in: .whitespaces).isEmpty }
        func spaced(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        guard let first = code.first, case .if(let opening)? = Self.directive(first.element.masked), spaced(opening) == spaced(condition) else {
            return "\(file) that does not open with #if \(condition)"
        }
        var depth = 0
        for (index, line) in code {
            switch Self.directive(line.masked) {
            case .if:
                depth += 1
            case .elseif, .else:
                if depth == 1 {
                    let word = Self.directive(line.masked) == .else ? "#else" : "#elseif"
                    return "\(file) whose #if \(condition) turns to \(word) at line \(index + 1), before the file ends"
                }
            case .endif:
                depth -= 1
                if depth == 0 {
                    return index == code.last?.offset ? nil : "\(file) whose #if \(condition) ends at line \(index + 1), before the file does"
                }
            case nil:
                break
            }
        }
        return nil
    }

    /// TraceKit's guard (ADR 0026; v0.1.0 item 5f): every file of the modules the `TraceKit` product is
    /// built from — `DataTracing` — sits wholly inside it. The App Store routine, a release build with
    /// neither define, then compiles them empty and links none of TraceKit, though `EmuKit` depends on it
    /// through the Tools pane's module; a personal build has it through `PERSONAL_BUILD`, and a tool's
    /// release build — istation-run's — through `-Xswiftc -DTRACEKIT`. TraceKit's files define it and never
    /// import it, so the personal-only rule, which reads this `||` as unguarded, finds nothing of theirs;
    /// a shipped file's import of TraceKit still sits under `#if PERSONAL_BUILD`, and under this guard fails.
    static let traceKitGuard = "PERSONAL_BUILD || TRACEKIT"

    /// The modules the package's `TraceKit` product is built from, as Package.swift's products list them.
    static func traceKitTargets() -> [String] {
        let manifest = Repository.text(Repository.manifest) ?? ""
        return Pattern.names(in: Pattern.captures(#"\.library\(name: "TraceKit", targets: \[([^\]]*)\]\)"#, in: manifest).first?.first ?? nil)
    }

    /// What breaks TraceKit's guard in `files`: a file it doesn't hold whole (`wholeFileGuardViolation`).
    static func traceKitGuardViolations(in files: [SourceFile]) -> Violations {
        var violations = Violations()
        for file in files {
            if let problem = Self.wholeFileGuardViolation(Self.code(of: file.lines), condition: Self.traceKitGuard, file: "a TraceKit file") {
                violations.add("TraceKit in an App Store build", file.path, problem)
            }
        }
        return violations
    }

    @Test("TraceKit compiles only into personal builds and the tools that ask for it: its every file sits wholly inside #if PERSONAL_BUILD || TRACEKIT")
    func traceKitCompilesOnlyWhereItIsWanted() throws {
        let map = try ModuleMap.load()
        let targets = Self.traceKitTargets()
        #expect(targets.contains("DataTracing"), "Package.swift's TraceKit product is unreadable, or no longer DataTracing's: \(targets)")
        var violations = Violations()
        for target in targets {
            guard let module = map.module(target) else {
                violations.add("TraceKit in an App Store build", "Package.swift", "the TraceKit product's \(target) is no module of the map")
                continue
            }
            let files = Repository.swiftFiles(under: module.sourcePath)
            if files.isEmpty { violations.add("TraceKit in an App Store build", module.sourcePath, "holds no Swift file") }
            violations.add(Self.traceKitGuardViolations(in: files))
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("The TraceKit check fails on a file of TraceKit the guard doesn't hold whole, or holds under another condition")
    func theTraceKitCheckCatchesItsViolations() {
        let path = "source/data/tracing/Planted.swift"
        let header = "// SPDX-License-Identifier: MIT\n// SPDX-FileCopyrightText: 2026 iStation contributors\n\n"
        func found(_ text: String) -> [String] { Self.traceKitGuardViolations(in: [SourceFile(path: path, text: header + text)]).lines }
        let unopened = "[TraceKit in an App Store build] \(path): a TraceKit file that does not open with #if PERSONAL_BUILD || TRACEKIT"
        #expect(found("import Foundation\npublic struct TraceRecord {}\n") == [unopened])
        #expect(found("import Foundation\n#if PERSONAL_BUILD || TRACEKIT\npublic struct TraceRecord {}\n#endif\n") == [unopened])
        // Personal builds alone leave a tool's release build without it; any other term, or a negation, ships it.
        for condition in ["PERSONAL_BUILD", "TRACEKIT", "DEBUG || TRACEKIT", "PERSONAL_BUILD || TRACEKIT || os(macOS)", "!PERSONAL_BUILD || TRACEKIT", "PERSONAL_BUILD && TRACEKIT"] {
            #expect(found("#if \(condition)\nimport Foundation\n#endif\n") == [unopened], "#if \(condition)")
        }
        #expect(found("#if PERSONAL_BUILD || TRACEKIT\n#endif\nimport Foundation\npublic struct TraceRecord {}\n") == [
            "[TraceKit in an App Store build] \(path): a TraceKit file whose #if PERSONAL_BUILD || TRACEKIT ends at line 5, before the file does",
        ])
        #expect(found("#if PERSONAL_BUILD || TRACEKIT\nimport Foundation\n#else\npublic struct TraceRecord {}\n#endif\n") == [
            "[TraceKit in an App Store build] \(path): a TraceKit file whose #if PERSONAL_BUILD || TRACEKIT turns to #else at line 6, before the file ends",
        ])
        #expect(found("#if PERSONAL_BUILD || TRACEKIT\nimport Foundation\n#elseif os(macOS)\npublic struct TraceRecord {}\n#endif\n") == [
            "[TraceKit in an App Store build] \(path): a TraceKit file whose #if PERSONAL_BUILD || TRACEKIT turns to #elseif at line 6, before the file ends",
        ])
        let whole = """
            /* What a trace records. */
            #if PERSONAL_BUILD  ||  TRACEKIT
            import Foundation
            #if os(macOS)
            public struct TraceRecord {}
            #else
            public struct TraceRecord: Sendable {}
            #endif
            #endif // PERSONAL_BUILD || TRACEKIT
            // Nothing after the guard but comments.
            """
        #expect(found(whole).isEmpty, "\(found(whole))")
        // The two rules agree: TraceKit's own file passes the personal-only check, while a shipped file that
        // imports TraceKit under TraceKit's guard is still a tool in a release build.
        #expect(Self.personalOnlyViolations(in: [SourceFile(path: path, text: header + whole)]).isEmpty)
        let importer = "source/presentation/player/ViewModels/Planted.swift"
        #expect(Self.personalOnlyViolations(in: [SourceFile(path: importer, text: header + "#if PERSONAL_BUILD || TRACEKIT\nimport DataTracing\n#endif\n")]).lines == [
            "[tool in a release build] \(importer):5: imports DataTracing outside #if PERSONAL_BUILD",
        ])
    }

    /// The cores' optimization (ADR 0027, item M4), as Package.swift must write it: one setting, `-O` in
    /// the debug configuration, which a module's settings add when the map marks it `derivedFrom:` a
    /// reference — a core — and no other's. Read with spaces squeezed, so only its words are pinned.
    static let coreOptimizationLine = #"let coreOptimization: [SwiftSetting] = [.unsafeFlags(["-O"], .when(configuration: .debug))]"#
    static let coreSettingsLine = "var swiftSettings: [SwiftSetting] { derivedFrom == .none ? settings : settings + coreOptimization }"
    static let moduleTargetStart = ".target(name: module.target,"

    /// What keeps a core from being optimized in the debug configuration, or optimizes something else, in
    /// `manifest`: the setting or the settings that add it missing or changed, a module target that
    /// doesn't take its module's settings, a test or support target that does, `coreOptimization` or an
    /// unsafe flag anywhere else, a compiler directive (which could leave the lines read here out of the
    /// build), and a map with no core in it. Comments, `//` and `/* … */`, are no code (`code(of:)`).
    static func coreOptimizationViolations(in manifest: String) -> Violations {
        var violations = Violations()
        let rule = "a core unoptimized in a personal build"
        func squeezed(_ line: String) -> String {
            line.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        }
        let lines = Self.code(of: manifest.components(separatedBy: .newlines)).map { squeezed($0.code) }
        var declaresSetting = false, addsItToCores = false, hasModuleTarget = false
        for (number, line) in lines.enumerated() where !line.isEmpty {
            let place = "Package.swift:\(number + 1)"
            if line == Self.coreOptimizationLine {
                declaresSetting = true
            } else if line == Self.coreSettingsLine {
                addsItToCores = true
            } else if line.hasPrefix("let coreOptimization") || line.hasPrefix("var swiftSettings") {
                violations.add(rule, place, "the cores' setting changed: \(line)")
            } else if line.hasPrefix("#") {
                violations.add(rule, place, "a compiler directive in the manifest: \(line)")
            } else if line.contains("unsafeFlags") {
                violations.add(rule, place, "an unsafe flag outside `coreOptimization`: \(line)")
            } else if line.contains("coreOptimization") {
                violations.add(rule, place, "`coreOptimization` used outside a module's settings: \(line)")
            }
            if line.hasPrefix(Self.moduleTargetStart) {
                hasModuleTarget = true
                if !line.contains("swiftSettings: module.swiftSettings") {
                    violations.add(rule, place, "a module's target that doesn't take its module's settings: \(line)")
                }
            } else if line.contains("module.swiftSettings") {
                violations.add(rule, place, "a module's settings given to a test or support target: \(line)")
            }
        }
        if !declaresSetting { violations.add(rule, "Package.swift", "no `\(Self.coreOptimizationLine)`") }
        if !addsItToCores { violations.add(rule, "Package.swift", "no `\(Self.coreSettingsLine)` in `Module`") }
        if !hasModuleTarget { violations.add(rule, "Package.swift", "no module target, `\(Self.moduleTargetStart) …`") }
        if !lines.contains(where: { $0.hasPrefix("Module(") && $0.contains("derivedFrom: .") && !$0.contains("derivedFrom: .none") }) {
            violations.add(rule, "Package.swift", "no module marked `derivedFrom:` a reference: no core to optimize")
        }
        return violations
    }

    @Test("The cores compile at -O in every build, the debug configuration too, and nothing else is optimized there (ADR 0027)")
    func theCoresAreOptimizedInEveryBuild() throws {
        let manifest = try #require(Repository.text(Repository.manifest), "Package.swift is unreadable")
        let violations = Self.coreOptimizationViolations(in: manifest)
        #expect(violations.isEmpty, "\(violations.report)")
        // The map's cores, as ModuleMap reads them, are the PS1's two at least.
        let cores = Set(try ModuleMap.load().modules.filter { $0.derivedFrom != "none" }.map(\.target))
        #expect(cores.isSuperset(of: ["BusinessR3000A", "BusinessPS1"]), "\(cores.sorted())")
    }

    @Test("The core-optimization check fails on each way Package.swift could leave a core unoptimized, or optimize something else")
    func theCoreOptimizationCheckCatchesItsViolations() throws {
        let manifest = try #require(Repository.text(Repository.manifest), "Package.swift is unreadable")
        func found(_ text: String) -> [String] { Self.coreOptimizationViolations(in: text).lines }
        func planted(_ old: String, _ new: String) throws -> String {
            try #require(manifest.contains(old), "the real Package.swift no longer holds `\(old)`")
            return manifest.replacingOccurrences(of: old, with: new)
        }
        #expect(found(manifest).isEmpty, "\(found(manifest))")
        let rule = "[a core unoptimized in a personal build] Package.swift"
        // The setting emptied, its flag or its condition changed: no core is optimized in the debug configuration.
        for broken in [
            #"let coreOptimization: [SwiftSetting] = []"#,
            #"let coreOptimization: [SwiftSetting] = [.unsafeFlags(["-Onone"], .when(configuration: .debug))]"#,
            #"let coreOptimization: [SwiftSetting] = [.unsafeFlags(["-O"], .when(configuration: .release))]"#,
            #"let coreOptimization: [SwiftSetting] = [.unsafeFlags(["-O"])]"#,
        ] {
            let text = try planted(Self.coreOptimizationLine, broken)
            #expect(found(text).contains("\(rule): no `\(Self.coreOptimizationLine)`"), "\(broken): \(found(text))")
        }
        // Every module optimized, or none: the settings no longer follow `derivedFrom:`.
        for broken in [
            "var swiftSettings: [SwiftSetting] { settings + coreOptimization }",
            "var swiftSettings: [SwiftSetting] { settings }",
        ] {
            let text = try planted(Self.coreSettingsLine, broken)
            #expect(found(text).contains("\(rule): no `\(Self.coreSettingsLine)` in `Module`"), "\(broken): \(found(text))")
        }
        // A module's target given the shared settings, or a test target given a module's.
        let shared = try planted("path: module.path, swiftSettings: module.swiftSettings),", "path: module.path, swiftSettings: settings),")
        #expect(found(shared).contains { $0.hasPrefix("\(rule):") && $0.contains("a module's target that doesn't take its module's settings") }, "\(found(shared))")
        let tests = try planted("exclude: testFixtures[module.target + \"Tests\"] ?? [],\n                swiftSettings: settings",
                                "exclude: testFixtures[module.target + \"Tests\"] ?? [],\n                swiftSettings: module.swiftSettings")
        #expect(found(tests).contains { $0.contains("a module's settings given to a test or support target") }, "\(found(tests))")
        let support = try planted("path: support.path, swiftSettings: settings)", "path: support.path, swiftSettings: module.swiftSettings)")
        #expect(found(support).contains { $0.contains("a module's settings given to a test or support target") }, "\(found(support))")
        // No module target the check can read.
        let renamed = try planted(Self.moduleTargetStart, ".target(name: module.name,")
        #expect(found(renamed).contains("\(rule): no module target, `\(Self.moduleTargetStart) …`"), "\(found(renamed))")
        // The real settings line out of the build — in a block comment, or under an #if — and another in its place.
        let indented = "    " + Self.coreSettingsLine
        let blockComment = try planted(indented, "    /* \(Self.coreSettingsLine) */\n    var swiftSettings: [SwiftSetting] { settings }")
        #expect(found(blockComment).contains("\(rule): no `\(Self.coreSettingsLine)` in `Module`"), "\(found(blockComment))")
        #expect(found(blockComment).contains { $0.contains("the cores' setting changed: var swiftSettings: [SwiftSetting] { settings }") }, "\(found(blockComment))")
        let ifFalse = try planted(indented, "    #if false\n\(indented)\n    #else\n    var swiftSettings: [SwiftSetting] { settings }\n    #endif")
        #expect(found(ifFalse).contains { $0.contains("a compiler directive in the manifest: #if false") }, "\(found(ifFalse))")
        // An unsafe flag, or the cores' setting, anywhere else.
        let elsewhere = try planted("let testFixtures:", "let other: [SwiftSetting] = [.unsafeFlags([\"-Ounchecked\"])]\nlet more = coreOptimization\nlet testFixtures:")
        #expect(found(elsewhere).contains { $0.contains("an unsafe flag outside `coreOptimization`") }, "\(found(elsewhere))")
        #expect(found(elsewhere).contains { $0.contains("`coreOptimization` used outside a module's settings") }, "\(found(elsewhere))")
        // No core in the map.
        let noCore = manifest.replacingOccurrences(of: ", derivedFrom: .projectPSX", with: "")
        #expect(found(noCore).contains("\(rule): no module marked `derivedFrom:` a reference: no core to optimize"), "\(found(noCore))")
        // Comments say what they like.
        let commented = try planted("let testFixtures:", "// let x: [SwiftSetting] = [.unsafeFlags([\"-O\"])] uses coreOptimization\nlet testFixtures:")
        #expect(found(commented).isEmpty, "\(found(commented))")
    }

    @Test("Tools, debug views and the core's personal-only symbols compile only into personal builds")
    func toolsArePersonalOnly() {
        let violations = Self.personalOnlyViolations(in: Self.shippedFiles)
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("The personal-only check fails on the debug snapshot or the tracing console named outside #if PERSONAL_BUILD")
    func thePersonalOnlyCheckCatchesItsViolations() {
        let planted = SourceFile(path: "source/presentation/player/ViewModels/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            import BusinessPS1
            /// Reads `PS1Console.debugSnapshot`: a comment, which doesn't count.
            let shipped = PS1Console().debugSnapshot // in a release build
            #if PERSONAL_BUILD
            let recorder = PS1TracingConsole<NoTracer>()
            #if os(macOS)
            let nested: PS1DebugSnapshot? = nil
            #endif
            #else
            let fallback: PS1DebugSnapshot? = nil
            #endif
            #if !PERSONAL_BUILD
            let negated = PS1TracingConsole<NoTracer>()
            #endif
            let label = "// debugSnapshot"
            #if PERSONAL_BUILD
            let inside = PS1TracingConsole<NoTracer>()
            #endif // PERSONAL_BUILD
            let after = PS1TracingConsole<NoTracer>()
            #if DEBUG || PERSONAL_BUILD
            let debugToo = PS1TracingConsole<NoTracer>()
            #endif
            #if (PERSONAL_BUILD && os(macOS))
            let macOnly: PS1DebugSnapshot? = nil
            #endif
            #if PERSONAL_BUILD
            let commented = PS1TracingConsole<NoTracer>()
            #endif /* PERSONAL_BUILD */
            let afterBlock = PS1TracingConsole<NoTracer>()
            #if PERSONAL_BUILD && os(iOS)
            let phone = PS1TracingConsole<NoTracer>()
            #else /* macOS, and every App Store build */
            let mac = PS1TracingConsole<NoTracer>()
            #endif
            /* /* nested */ debugSnapshot, still in a comment */
            let pattern = "/*"
            let afterString = PS1Console().debugSnapshot
            /*
            #if PERSONAL_BUILD
            */ let opened: PS1DebugSnapshot? = nil
            #if PERSONAL_BUILD
            let personal = PS1TracingConsole<NoTracer>()
            #elseif(os(macOS))
            let parenthesized: PS1DebugSnapshot? = nil
            #endif
            #if PERSONAL_BUILD
            let personalToo = PS1TracingConsole<NoTracer>()
            #elseif\tos(macOS)
            let tabbed: PS1DebugSnapshot? = nil
            #endif
            #if(PERSONAL_BUILD)
            let guardedToo = PS1TracingConsole<NoTracer>()
            #endif
            #if PERSONAL_BUILD
            #if(DEBUG)
            let debugBuild = 1
            #endif
            let stillPersonal = PS1TracingConsole<NoTracer>()
            #endif
            let tip = #"say "hi"#; let site = "https://example.invalid"; let raw = PS1Console().debugSnapshot
            let text = \"\"\"
            #if PERSONAL_BUILD
            \"\"\"
            let inText: PS1DebugSnapshot? = nil
            """)
        let violations = Self.personalOnlyViolations(in: [planted])
        let flagged = violations.lines.map { Pattern.captures(#"Planted\.swift:(\d+): names (\w+)"#, in: $0).first ?? [] }
        let expected: [[String?]] = [
            ["4", "debugSnapshot"], ["11", "PS1DebugSnapshot"], ["14", "PS1TracingConsole"], ["16", "debugSnapshot"], ["20", "PS1TracingConsole"], ["22", "PS1TracingConsole"],
            ["30", "PS1TracingConsole"], ["34", "PS1TracingConsole"], ["38", "debugSnapshot"], ["41", "PS1DebugSnapshot"],
            // A directive a parenthesis or a tab follows is one; a raw string's quote, or an #if in a string, is no code.
            ["45", "PS1DebugSnapshot"], ["50", "PS1DebugSnapshot"], ["61", "debugSnapshot"], ["65", "PS1DebugSnapshot"],
        ]
        #expect(flagged == expected, "\(violations.report)")
        let guarded = SourceFile(path: "source/business/ps1/Guarded.swift", text: """
            #if PERSONAL_BUILD
            public struct PS1DebugSnapshot {}
            #endif
            """)
        #expect(Self.personalOnlyViolations(in: [guarded]).isEmpty)
    }

    @Test("The personal-only check fails on the core's or the session's VRAM snapshot named outside #if PERSONAL_BUILD")
    func theVRAMSnapshotStaysOutOfAppStoreBuilds() {
        #expect(Self.personalOnlySymbols.contains("vramSnapshot"))
        let planted = SourceFile(path: "source/presentation/player/ViewModels/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            import BusinessPS1
            let picture = PS1Console().picture // the picture is every build's
            let shipped = PS1Console().vramSnapshot
            #if PERSONAL_BUILD
            let personal = PS1Console().vramSnapshot
            #else
            let fallback = PS1Console().vramSnapshot
            #endif
            #if PERSONAL_BUILD || os(macOS)
            let either = PS1Console().vramSnapshot
            #endif
            let throughTheSession = await session.vramSnapshot() // the session's, through its controls
            #if PERSONAL_BUILD
            let tools = await session.vramSnapshot()
            #endif
            /// `vramSnapshot`, in a comment, which doesn't count.
            """)
        let flagged = Self.personalOnlyViolations(in: [planted]).lines.map { Pattern.captures(#"Planted\.swift:(\d+): names (\w+)"#, in: $0).first ?? [] }
        #expect(flagged == [["4", "vramSnapshot"], ["8", "vramSnapshot"], ["11", "vramSnapshot"], ["13", "vramSnapshot"]], "\(Self.personalOnlyViolations(in: [planted]).report)")
        let declared = SourceFile(path: "source/business/ps1/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            #if PERSONAL_BUILD
            extension PS1Console {
                public var vramSnapshot: [UInt16]? { nil }
            }
            #endif
            """)
        #expect(Self.personalOnlyViolations(in: [declared]).isEmpty)

        // The session's: its controls' requirement and its actor's member, each under the guard, as
        // `ConsoleSessionControls.swift` and `ConsoleSession.swift` declare them; and unguarded, flagged.
        let session = SourceFile(path: "source/business/session/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            public protocol PlantedControls: Sendable {
                func stop() async
                #if PERSONAL_BUILD
                func vramSnapshot() async -> [UInt16]?
                #endif
            }
            public actor PlantedSession {
                #if PERSONAL_BUILD
                public func vramSnapshot() -> [UInt16]? { nil }
                #endif
                public func shipped() -> [UInt16]? { console?.vramSnapshot }
            }
            """)
        let sessionFlagged = Self.personalOnlyViolations(in: [session]).lines.map { Pattern.captures(#"Planted\.swift:(\d+): names (\w+)"#, in: $0).first ?? [] }
        #expect(sessionFlagged == [["12", "vramSnapshot"]], "\(Self.personalOnlyViolations(in: [session]).report)")
    }

    @Test("The personal-only check fails on Settings' Personal tab, its case or its options named outside #if PERSONAL_BUILD")
    func thePersonalTabStaysOutOfAppStoreBuilds() {
        let planted = SourceFile(path: "source/presentation/settings/Views/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            #if PERSONAL_BUILD
            let tab = PersonalSettingsView(viewModel: settings)
            #else
            let drawer = settings.showsDebugDrawer
            #endif
            settings.keepBIOSPutchar(false)
            #if PERSONAL_BUILD
            settings.showDebugDrawer(settings.keepsBIOSPutchar)
            let opensOnPersonal = settings.tab == .personal
            #endif
            private var opensOnPersonal: Bool { viewModel.tab == .personal }
            let name = SettingsText.personal // .personal, in a comment
            #if PERSONAL_BUILD || os(macOS)
            let either = settings.showsDebugDrawer
            #endif
            #if !(PERSONAL_BUILD)
            let negated = PersonalSettingsView(viewModel: settings)
            #endif
            #if os(macOS) && (PERSONAL_BUILD)
            let both = settings.keepsBIOSPutchar
            #endif
            settings.showDebugDrawer(false)
            let keeps = settings.keepsBIOSPutchar
            """)
        let violations = Self.personalOnlyViolations(in: [planted])
        let flagged = violations.lines.map { Pattern.captures(#"Planted\.swift:(\d+): names ([.\w]+)"#, in: $0).first ?? [] }
        #expect(flagged == [
            ["5", "showsDebugDrawer"], ["7", "keepBIOSPutchar"], ["12", ".personal"], ["13", ".personal"], ["15", "showsDebugDrawer"], ["18", "PersonalSettingsView"],
            ["23", "showDebugDrawer"], ["24", "keepsBIOSPutchar"],
        ], "\(violations.report)")
        // The app sees the tab through its import; a module that can't see it may say .personal of its own.
        let app = SourceFile(path: "apps/macos/Sources/Planted.swift", text: "import PresentationSettings\nlet tab: SettingsTab = .personal\n")
        #expect(Self.personalOnlyViolations(in: [app]).lines.contains { $0.contains("Planted.swift:2: names .personal") })
        let elsewhere = SourceFile(path: "source/presentation/library/Models/Planted.swift", text: "import PresentationStyles\nlet kind = Kind.personal\n")
        #expect(Self.personalOnlyViolations(in: [elsewhere]).isEmpty)
        let debugView = SourceFile(path: "source/presentation/settings/Debug/PersonalSettingsView.swift", text: """
            // SPDX-License-Identifier: MIT
            import SwiftUI
            #if PERSONAL_BUILD
            struct PersonalSettingsView: View {}
            #endif
            """)
        #expect(Self.personalOnlyViolations(in: [debugView]).lines.contains { $0.contains("does not open with #if PERSONAL_BUILD") })
        // The guard holds the whole file: closed at once, or turned to its #else, it leaves the view in a release build.
        let debugPath = "source/presentation/settings/Debug/ProbeMemoryView.swift"
        let closedAtOnce = SourceFile(path: debugPath, text: """
            // SPDX-License-Identifier: MIT
            #if PERSONAL_BUILD
            #endif
            import SwiftUI
            struct ProbeMemoryView: View {}
            """)
        #expect(Self.personalOnlyViolations(in: [closedAtOnce]).lines == [
            "[tool in a release build] \(debugPath): a debug view whose #if PERSONAL_BUILD ends at line 3, before the file does",
        ])
        let turned = SourceFile(path: debugPath, text: """
            // SPDX-License-Identifier: MIT
            #if PERSONAL_BUILD
            import SwiftUI
            #else
            struct ProbeMemoryView {}
            #endif
            """)
        #expect(Self.personalOnlyViolations(in: [turned]).lines == [
            "[tool in a release build] \(debugPath): a debug view whose #if PERSONAL_BUILD turns to #else at line 4, before the file ends",
        ])
        let whole = SourceFile(path: debugPath, text: """
            // SPDX-License-Identifier: MIT
            /* A header in a block comment. */

            #if PERSONAL_BUILD
            import SwiftUI
            #if os(macOS)
            struct ProbeMemoryView: View {}
            #else
            struct ProbePhoneView: View {}
            #endif
            #endif // PERSONAL_BUILD
            """)
        #expect(Self.personalOnlyViolations(in: [whole]).isEmpty, "\(Self.personalOnlyViolations(in: [whole]).report)")
    }

    @Test("The personal-only check fails on the Tools pane's module or its names outside #if PERSONAL_BUILD")
    func theToolsStayOutOfAppStoreBuilds() throws {
        let planted = SourceFile(path: "apps/macos/Sources/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            import PresentationTools
            #if PERSONAL_BUILD
            import PresentationTools
            let tools = ToolsViewModel(session: session, recorder: TraceRecorderViewModel(folder: traces, home: home, bios: nil))
            let pane = ToolsView(tools: tools).traceRecording(tools.recorder)
            #else
            let pane = ToolsView(tools: tools)
            #endif
            let bios = TraceBIOS(url: url) { [] } // ToolsView, in a comment
            #if PERSONAL_BUILD || os(macOS)
            let compare = TraceCompareViewModel()
            #endif
            let grid = ConsoleValuesGrid(tools.special, columns: 2)
            #if PERSONAL_BUILD
            let shown = ToolsVRAMView(vram: VRAMViewModel(session: session))
            #endif
            let unguarded = ToolsVRAMView(vram: tools.vram) // 5g's VRAM tab, outside the guard
            """)
        let violations = Self.personalOnlyViolations(in: [planted])
        let lines = violations.lines.map { Pattern.captures(#"Planted\.swift:(\d+): (?:imports|names) (\w+)"#, in: $0).first ?? [] }
        #expect(lines == [
            ["2", "PresentationTools"], ["8", "ToolsView"], ["10", "TraceBIOS"], ["12", "TraceCompareViewModel"], ["14", "ConsoleValuesGrid"],
            ["18", "ToolsVRAMView"],
        ], "\(violations.report)")
        let first = try #require(Self.personalOnlySymbols.firstIndex(of: "ToolsView"))
        let everyName = Self.personalOnlySymbols[first..<(first + 14)]
        #expect(Array(everyName) == [
            "ToolsView", "ToolsViewModel", "TraceRecorderViewModel", "TraceCompareViewModel", "TraceBIOS", "TraceOptions",
            "TraceReport", "TraceStep", "TraceComparison", "ConsoleValue", "ConsoleValuesGrid", "traceRecording", "VRAMViewModel", "ToolsVRAMView",
        ])
        for name in everyName {
            let use = SourceFile(path: "apps/macos/Sources/Planted.swift", text: "let planted = \(name)\n")
            #expect(Self.personalOnlyViolations(in: [use]).lines == ["[tool in a release build] apps/macos/Sources/Planted.swift:1: names \(name) outside #if PERSONAL_BUILD"])
        }
    }

    @Test("The personal-only check fails on what wires the Tools pane in — the library's Tools place, the player's drawer, the Tools menu, the trace folder, the app's own — outside #if PERSONAL_BUILD")
    func theToolsWiringStaysOutOfAppStoreBuilds() {
        // Every name 5f wired the pane in with, used outside the guard in the app.
        for name in Self.personalIntegrationSymbols {
            let use = SourceFile(path: "apps/macos/Sources/Planted.swift", text: "let planted = \(name)\n")
            #expect(Self.personalOnlyViolations(in: [use]).lines == ["[tool in a release build] apps/macos/Sources/Planted.swift:1: names \(name) outside #if PERSONAL_BUILD"], "\(name)")
        }
        // The app's Tools menu and drawer as 5f wrote them pass under the guard, and fail outside it.
        let planted = SourceFile(path: "apps/macos/Sources/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            import PresentationLibrary
            #if PERSONAL_BUILD
            CommandMenu(Shortcut.Menu.tools.title) { LibraryMenuItem.place(.tools, of: library) { showsLibrary } }
            let player = PlayerViewModel(session: session) { settings.showsDebugDrawer }
            #endif
            let item = LibraryMenuItem.place(.tools, of: library) { showsLibrary }
            let drawer = DebugDrawerMenuItem(viewModel: player) { true }
            let heading = LibraryPlace.Section.personalBuild.title
            """)
        let lines = Self.personalOnlyViolations(in: [planted]).lines.map { Pattern.captures(#"Planted\.swift:(\d+): names \.?(\w+)"#, in: $0).first ?? [] }
        #expect(lines == [["7", "tools"], ["8", "DebugDrawerMenuItem"], ["9", "personalBuild"]], "\(Self.personalOnlyViolations(in: [planted]).report)")
        // The library's own folder can't name its Tools place outside the guard either; a module that
        // can't see the library may say .tools of its own, as styles' Symbols.tools and Shortcut.tools do.
        let library = SourceFile(path: "source/presentation/library/Models/Planted.swift", text: "import PresentationStyles\nlet place: LibraryPlace = .tools\n")
        #expect(Self.personalOnlyViolations(in: [library]).lines.contains { $0.contains("Planted.swift:2: names .tools") })
        let styles = SourceFile(path: "source/presentation/styles/Models/Planted.swift", text: "let symbol = Symbols.tools\nlet key = Shortcut.tools\n")
        #expect(Self.personalOnlyViolations(in: [styles]).isEmpty)
        // The app's Tools pane, handed to the main window, and Settings' kept trace folder: their names
        // too (the fixer's, 2026-11-28).
        for name in ["personalTools", "chosenTraceFolder", "keptTraceFolder"] {
            #expect(Self.personalIntegrationSymbols.contains(name), "\(name)")
        }
        let app = SourceFile(path: "apps/macos/Sources/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            #if PERSONAL_BUILD
            @State private var personalTools: ToolsViewModel
            #endif
            MainWindow(player: player).environment(personalTools)
            """)
        #expect(Self.personalOnlyViolations(in: [app]).lines == ["[tool in a release build] apps/macos/Sources/Planted.swift:5: names personalTools outside #if PERSONAL_BUILD"])
        let settings = SourceFile(path: "source/presentation/settings/ViewModels/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            #if PERSONAL_BUILD
            chosenTraceFolder = keptTraceFolder()
            #endif
            chosenTraceFolder = keptTraceFolder()
            """)
        #expect(Self.personalOnlyViolations(in: [settings]).lines == ["[tool in a release build] source/presentation/settings/ViewModels/Planted.swift:5: names chosenTraceFolder outside #if PERSONAL_BUILD"])
        // A personal-only case declared outside its guard, in the folder that declares it, alone or in a
        // list; the same word in a folder that can't see it is that folder's own.
        let declared = SourceFile(path: "source/presentation/library/Models/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            public enum LibraryPlace {
                case allGames
                #if PERSONAL_BUILD
                case tools
                #endif
                case tools
                public enum Section { case library, console, personalBuild }
                case recentlyPlayed, tools
            }
            """)
        let cases = Self.personalOnlyViolations(in: [declared]).lines.map { Pattern.captures(#"Planted\.swift:(\d+): declares case (\w+)"#, in: $0).first ?? [] }
        #expect(cases == [["7", "tools"], ["8", "personalBuild"], ["9", "tools"]], "\(Self.personalOnlyViolations(in: [declared]).report)")
        let tab = SourceFile(path: "source/presentation/settings/Models/Planted.swift", text: "public enum SettingsTab: String { case appearance\n case personal }\n")
        #expect(Self.personalOnlyViolations(in: [tab]).lines == ["[tool in a release build] source/presentation/settings/Models/Planted.swift:2: declares case personal outside #if PERSONAL_BUILD"])
        let menu = SourceFile(path: "source/presentation/styles/Models/Planted.swift", text: "public enum Menu { case file, tools }\n")
        #expect(Self.personalOnlyViolations(in: [menu]).isEmpty, "styles' own Tools menu")
    }

    @Test("The personal-only check fails on the session's recording run named outside #if PERSONAL_BUILD")
    func theRecordingRunStaysOutOfAppStoreBuilds() {
        for name in ["ConsoleRecording", "ConsoleRecorder", "RecordingConsole"] {
            #expect(Self.personalOnlySymbols.contains(name), "\(name)")
            let use = SourceFile(path: "source/presentation/tools/Debug/Models/Planted.swift", text: "let planted = \(name).self\n")
            #expect(Self.personalOnlyViolations(in: [use]).lines.contains("[tool in a release build] source/presentation/tools/Debug/Models/Planted.swift:1: names \(name) outside #if PERSONAL_BUILD"), "\(name)")
        }
        let guarded = SourceFile(path: "source/business/session/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            #if PERSONAL_BUILD
            public enum ConsoleRecording {}
            public protocol ConsoleRecorder {}
            public struct RecordingConsole<Tracer> {}
            #endif
            """)
        #expect(Self.personalOnlyViolations(in: [guarded]).isEmpty)
    }

    /// The files that may write a key (5e): the design's shortcut list, the modifier that binds one of its
    /// shortcuts, and the keycap that draws a SwiftUI shortcut's glyphs. Everything else takes its keys
    /// from the list, so the menus and the Keyboard Shortcuts sheet can't disagree.
    static let keyFiles: Set<String> = [
        "source/presentation/styles/Models/Shortcut.swift",
        "source/presentation/styles/Components/ShortcutBinding.swift",
        "source/presentation/styles/Components/Keycap.swift",
    ]

    /// What breaks the shortcut rule in `files`, outside `keyFiles` and comments: a SwiftUI key or
    /// shortcut built by hand (`KeyEquivalent`, `KeyboardShortcut(…)` or `KeyboardShortcut.init(…)`, an
    /// `.init(…)` on a line that names `KeyboardShortcut`, `EventModifiers`, `.cancelAction`, which is
    /// Esc), a `keyboardShortcut(…)`, with its dot or bare as a `View` extension calls it, given a
    /// character, a named key, modifiers, an `.init(…)` or a `KeyboardShortcut`, a list shortcut's
    /// `.keyEquivalent`, which binds it even while it is off, a key handled by hand with SwiftUI's
    /// `onKeyPress` in any of its forms (`"w"`, `keys:`, `characters:`, a trailing closure alone), dotted
    /// or bare, an AppKit or UIKit key (`keyEquivalent:` or `keyEquivalent =` without the dot, as an
    /// `NSMenuItem` takes one, `keyEquivalentModifierMask`, `UIKeyCommand`) or key handled by hand (an
    /// `NSEvent` monitor, `addLocalMonitorForEvents` or `addGlobalMonitorForEvents`, an override of
    /// `keyDown(with:)`, `performKeyEquivalent(with:)` or `pressesBegan(_:with:)`), and a key's glyph
    /// (⌘ ⌃ ⌥ ⇧ ⌫ ↩) written into the code, or its `\u{…}` escape, a raw string's `\#u{…}` too, as a
    /// tooltip naming its key would. A key or a call is looked for in the code with strings blanked, so a
    /// string's words are none; a glyph, and what a `keyboardShortcut(…)` is given, in the code itself. A
    /// shortcut is bound with `.shortcut(.name)`; `.keyboardShortcut(.defaultAction)`, the system's Return
    /// for a sheet's or alert's default button, which the design's list doesn't name, and a shortcut
    /// worked out from the list (`Shortcut.name.keyboardShortcut`, nil while it is off) pass. 6e's game
    /// keys, plain keys the game takes, are not the list's: they will need a carve-out of their own here
    /// when they come, the key-down handling that reads them among it. It reads the source line by line,
    /// not types: a key or modifier built across several lines, under a type alias, or worked out at run
    /// time (a glyph from its scalar) can pass it, which review holds.
    static func keyViolations(in files: [SourceFile]) -> Violations {
        var violations = Violations()
        let handMade = #"\bKeyEquivalent\b|\bKeyboardShortcut\s*(\.\s*init\s*)?\(|\bEventModifiers\b|\.cancelAction\b"#
        let builtFromType = #"\bKeyboardShortcut\b.*\.\s*init\s*\("#
        let handled = #"(?<![\w])\.?\s*onKeyPress\b"#
        let platformKey = #"(?<![.\w])keyEquivalent\s*[:=]|\bkeyEquivalentModifierMask\b|\bUIKeyCommand\b"#
            + #"|\badd(?:Local|Global)MonitorForEvents\b|\bfunc\s+(?:keyDown|performKeyEquivalent|pressesBegan)\b"#
        let glyph = #"[⌘⌃⌥⇧⌫↩]|\\[#]*u\{0*(?i:2318|2303|2325|21E7|232B|21A9)\}"#
        let namedKey = #"^\s*\.(return|escape|delete|deleteForward|space|tab|upArrow|downArrow|leftArrow|rightArrow|home|end|pageUp|pageDown|clear)\b"#
        for file in files where !keyFiles.contains(file.path) {
            for (number, line) in Self.code(of: file.lines).enumerated() {
                let place = "\(file.path):\(number + 1)", masked = line.masked
                if Pattern.matches(handMade, in: masked) || Pattern.matches(builtFromType, in: masked) {
                    violations.add("key written by hand", place, "builds a key; take it from the shortcut list (Shortcut)")
                }
                for argument in Self.captures(#"(?<![\w])\.?\s*keyboardShortcut\s*\(([^)]*)"#, group: 1, in: line)
                where argument.contains("\"") || argument.contains("modifiers:") || Pattern.matches(namedKey, in: argument)
                    || Pattern.matches(#"\.\s*init\s*\(|\bKeyboardShortcut\b"#, in: argument) {
                    violations.add("key written by hand", place, "binds .keyboardShortcut(\(argument)); bind .shortcut(.name) from the shortcut list")
                }
                if Pattern.matches(#"\.keyEquivalent\b"#, in: masked) {
                    violations.add("key written by hand", place, "takes a shortcut's .keyEquivalent, which binds it even while it is off; bind .shortcut(.name)")
                }
                if Pattern.matches(handled, in: masked) {
                    violations.add("key written by hand", place, "handles a key with .onKeyPress(…); bind .shortcut(.name) from the shortcut list")
                }
                if Pattern.matches(platformKey, in: masked) {
                    violations.add("key written by hand", place, "builds or handles an AppKit or UIKit key; bind .shortcut(.name) from the shortcut list")
                }
                if Pattern.matches(glyph, in: line.code) {
                    violations.add("key written by hand", place, "writes a key's glyph; take it from the shortcut list (glyphs, help(_:))")
                }
            }
        }
        return violations
    }

    @Test("Every key the apps bind or name comes from the design's shortcut list")
    func keysComeFromTheShortcutList() {
        let violations = Self.keyViolations(in: Self.shippedFiles)
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("The shortcut rule fails on a key, a modifier or a glyph written outside the shortcut list")
    func theShortcutRuleCatchesItsViolations() {
        let planted = SourceFile(path: "source/presentation/library/Views/Planted.swift", text: """
            // SPDX-License-Identifier: MIT
            /// Opens it: ⌘O, a comment, which doesn't count.
            Button("Open") { open() }.keyboardShortcut("o")
            Button("Open") { open() }.keyboardShortcut(.return, modifiers: [])
            Button("Cancel") { cancel() }.keyboardShortcut(.cancelAction)
            Button("Play") { play() }.keyboardShortcut(KeyEquivalent("p"))
            let stop = KeyboardShortcut(".", modifiers: .command)
            let held: EventModifiers = [.command]
            Button("Add") { add() }.help("Add Games (⌘O)")
            Button("Add") { add() }.shortcut(.addGames).help(Shortcut.addGames.help("Add Games"))
            Button("Done") { done() }.keyboardShortcut(.defaultAction)
            Button(action.title) { perform(action) }.keyboardShortcut(shortcut(for: action)) // ⌘.
            Button("Exit") { exit() }.keyboardShortcut(.escape)
            Button("Done") { done() }.keyboardShortcut(.init(.escape))
            private static var resetKey: KeyboardShortcut { KeyboardShortcut.init("r") }
            private static var stopKey: KeyboardShortcut { .init(".") }
            Button("Save") { save() }.keyboardShortcut(Shortcut.saveState.keyEquivalent)
            Button("Stop") { stop() }.keyboardShortcut(Shortcut.stopJob.keyboardShortcut)
            private func key(for action: Action) -> KeyboardShortcut? { action.isStop ? Shortcut.stopJob.keyboardShortcut : nil }
            Text(name).onKeyPress("w") { close(); return .handled }
            Grid {}.onKeyPress(keys: [.upArrow, .downArrow]) { _ in .handled }
            let find = NSMenuItem(title: "Find", action: #selector(find), keyEquivalent: "f")
            find.keyEquivalentModifierMask = [.command, .control]
            let cancel = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(cancel))
            extension View { func plantedCloses() -> some View { keyboardShortcut("w", modifiers: .command) } }
            extension View { func plantedExits(_ action: @escaping () -> Void) -> some View { onKeyPress(.escape) { action(); return .handled } } }
            let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in event.charactersIgnoringModifiers == "w" ? nil : event }
            override func keyDown(with event: NSEvent) { if event.keyCode == 53 { window?.performClose(nil) } }
            override func performKeyEquivalent(with event: NSEvent) -> Bool { false }
            override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {}
            Button("Add") { add() }.help("Add Games (\\u{2318}O)")
            Button("Add") { add() }.help("Add Folder (\\u{21e7}\\u{02318}O)")
            /* Opens it: ⌘O, a block comment, which doesn't count. */
            let sheet = keyboardShortcutsSheet(viewModel)
            Text(name).onKeyPress { press in press.characters == "w" ? .handled : .ignored }
            Button("Add") { add() }.help(#"Add Games (\\#u{2318}O)"#)
            let tip = #"say "hi"#; let site = "https://example.invalid"; let key = KeyEquivalent("w")
            let note = "UIKeyCommand and keyEquivalent: are a string's words, not a key"
            """)
        let flagged = Self.keyViolations(in: [planted]).lines.compactMap { Pattern.captures(#"Planted\.swift:(\d+):"#, in: $0).first?.first ?? nil }
        #expect(flagged == [
            "3", "4", "5", "6", "6", "7", "8", "9", "13", "14", "15", "16", "17", "20", "21", "22", "23", "24",
            "25", "26", "27", "28", "29", "30", "31", "32",
            // onKeyPress with a trailing closure alone, a glyph's raw-string escape, and a key after a raw string's quote.
            "35", "36", "37",
        ], "\(Self.keyViolations(in: [planted]).report)")
        let list = SourceFile(path: "source/presentation/styles/Models/Shortcut.swift", text: """
            public static let addGames = Shortcut("addGames", .library, "Add Games…", .character("o"), .command, .menuItem(.file), item: "5d", isOn: true)
            case .return: "↩"
            """)
        #expect(Self.keyViolations(in: [list]).isEmpty)
    }

    /// Each app and the SDK its routines' identifiers are conditioned on.
    static let appSDKs: [(app: String, sdk: String)] = [("macos", "macosx*"), ("ios", "iphone*")]

    /// What is wrong with the routines' identities (CLAUDE.md → Development runs on the personal channel):
    /// each app's personal and App Store bundle identifiers set in the routines' xcconfigs and different;
    /// the personal build named as one; and no target setting in the project overriding either routine.
    static func routineIdentityViolations(personal: String, appStore: String, project: String) -> Violations {
        var violations = Violations()
        func setting(_ key: String, in config: String) -> String? {
            Pattern.captures("^" + NSRegularExpression.escapedPattern(for: key) + #" = (.+?)\s*$"#, in: config, options: [.anchorsMatchLines]).first?.first ?? nil
        }
        for (app, sdk) in appSDKs {
            let key = "PRODUCT_BUNDLE_IDENTIFIER[sdk=\(sdk)]"
            let personalID = setting(key, in: personal), appStoreID = setting(key, in: appStore)
            if personalID == nil { violations.add("routine identity", "apps/Config/Personal.xcconfig", "sets no \(key) for the \(app) app") }
            if appStoreID == nil { violations.add("routine identity", "apps/Config/AppStore.xcconfig", "sets no \(key) for the \(app) app") }
            if let id = personalID, id == appStoreID {
                violations.add("routine identity", "apps/Config", "the \(app) app's personal and App Store routines share \(id): a personal build would read and write the App Store app's container")
            }
        }
        for key in ["PRODUCT_NAME", "INFOPLIST_KEY_CFBundleDisplayName"] where !(setting(key, in: personal)?.contains("Personal") ?? false) {
            violations.add("routine identity", "apps/Config/Personal.xcconfig", "\(key) doesn't name the personal build as one")
        }
        for key in ["PRODUCT_BUNDLE_IDENTIFIER", "PRODUCT_NAME", "INFOPLIST_KEY_CFBundleDisplayName"] where Pattern.matches(#"^\s*"# + key + " = ", in: project) {
            violations.add("routine identity", "iStation.xcodeproj/project.pbxproj", "a target sets \(key), which overrides both routines' xcconfigs")
        }
        return violations
    }

    @Test("Each app's personal and App Store routines have their own identity, and the personal build says so")
    func routinesHaveTheirOwnIdentity() {
        let config = Repository.package.appendingPathComponent("apps/Config")
        let violations = Self.routineIdentityViolations(
            personal: Repository.text(config.appendingPathComponent("Personal.xcconfig")) ?? "",
            appStore: Repository.text(config.appendingPathComponent("AppStore.xcconfig")) ?? "",
            project: Repository.text(Repository.package.appendingPathComponent("iStation.xcodeproj/project.pbxproj")) ?? "")
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("The identity check fails on a personal identifier equal to the App Store one, and on a target override")
    func theIdentityCheckCatchesItsViolations() {
        let appStore = "PRODUCT_BUNDLE_IDENTIFIER[sdk=macosx*] = local.istation.macos\nPRODUCT_BUNDLE_IDENTIFIER[sdk=iphone*] = local.istation.ios\n"
        let named = "PRODUCT_NAME = iStation Personal\nINFOPLIST_KEY_CFBundleDisplayName = iStation Personal\n"
        let shared = Self.routineIdentityViolations(
            personal: "PRODUCT_BUNDLE_IDENTIFIER[sdk=macosx*] = local.istation.macos\nPRODUCT_BUNDLE_IDENTIFIER[sdk=iphone*] = local.istation.ios.personal\n" + named,
            appStore: appStore, project: "")
        #expect(shared.lines.count == 1 && shared.report.contains("macos app's personal and App Store routines share local.istation.macos"), "\(shared.report)")
        let overridden = Self.routineIdentityViolations(
            personal: "PRODUCT_BUNDLE_IDENTIFIER[sdk=macosx*] = local.istation.macos.personal\nPRODUCT_BUNDLE_IDENTIFIER[sdk=iphone*] = local.istation.ios.personal\n" + named,
            appStore: appStore, project: "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = local.istation.macos;\n")
        #expect(overridden.lines.count == 1 && overridden.report.contains("overrides both routines"), "\(overridden.report)")
    }

    @Test("App Store entitlements never allow unsigned executable memory or debugging, and every app has both routines")
    func appStoreEntitlementsAreClean() {
        var violations = Violations()
        // macOS spells the debugging key com.apple.security.get-task-allow, iOS plain get-task-allow.
        let forbidden = ["com.apple.security.cs.allow-unsigned-executable-memory", "com.apple.security.get-task-allow", "<key>get-task-allow</key>"]
        let root = Repository.root.standardizedFileURL
        let skipped: Set<String> = [".git", ".build", ".swiftpm", "build", "DerivedData", "worktrees"]
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        var appStoreFiles = 0
        while let url = enumerator?.nextObject() as? URL {
            if skipped.contains(url.lastPathComponent) {
                enumerator?.skipDescendants()
                continue
            }
            guard url.lastPathComponent == "AppStore.entitlements", let text = Repository.text(url) else { continue }
            appStoreFiles += 1
            let path = String(url.standardizedFileURL.path.dropFirst(root.path.count + 1))
            for key in forbidden where text.contains(key) {
                violations.add("debugging in an App Store build", path, "carries \(key)")
            }
        }
        if appStoreFiles == 0 { violations.add("debugging in an App Store build", "lib/src/darwin/apps", "no AppStore.entitlements found") }
        let apps = Repository.package.appendingPathComponent("apps")
        for app in Repository.subdirectories(of: apps) where app != "Config" {
            for routine in ["AppStore", "Personal"] where !Repository.exists(apps.appendingPathComponent("\(app)/\(routine).entitlements")) {
                violations.add("missing routine", "lib/src/darwin/apps/\(app)", "has no \(routine).entitlements")
            }
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }

    // MARK: - Provenance (ADR 0014)

    /// Each reference a module may be ported from: its repository, its licence, its entry in the list.
    static let references: [String: (repository: String, licence: String, acknowledgement: String)] = [
        "projectPSX": ("BluestormDNA/ProjectPSX/", "MIT", "ProjectPSX"),
        "play": ("jpd002/Play-/", "BSD-2-Clause", "Play!"),
    ]

    /// Every Swift file whose header these rules read: the package's and the apps'.
    static var headedFiles: [SourceFile] {
        Repository.swiftFiles(under: "source") + Repository.swiftFiles(under: "tests") + Repository.swiftFiles(under: "apps")
    }

    /// The licence a file's first line names, if it is an SPDX header.
    static func licence(of file: SourceFile) -> String? {
        Pattern.captures(#"^// SPDX-License-Identifier: (\S+)$"#, in: file.lines.first ?? "").first?.first ?? nil
    }

    @Test("Every Swift file opens with its SPDX header, and every licence it names has its text")
    func everyFileHasItsHeader() {
        var violations = Violations()
        for file in Self.headedFiles {
            guard let licence = Self.licence(of: file) else {
                violations.add("missing SPDX header", file.path, "line 1 is not `// SPDX-License-Identifier: <id>`")
                continue
            }
            if file.lines.count < 2 || !file.lines[1].hasPrefix("// SPDX-FileCopyrightText: ") {
                violations.add("missing SPDX header", file.path, "line 2 is not `// SPDX-FileCopyrightText: <holders>`")
            }
            if !Repository.exists(Repository.root.appendingPathComponent("LICENSES/\(licence).txt")) {
                violations.add("unknown licence", file.path, "names \(licence), which has no LICENSES/\(licence).txt")
            }
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("Every file in a ported module names its source file and carries its reference's licence")
    func portedModulesNameTheirSources() throws {
        var violations = Violations()
        let map = try ModuleMap.load()
        for module in map.modules where module.derivedFrom != "none" {
            guard let reference = Self.references[module.derivedFrom] else {
                violations.add("unknown reference", "Package.swift", "\(module.target) derives from \(module.derivedFrom)")
                continue
            }
            for file in Repository.swiftFiles(under: module.sourcePath) {
                let provenance = file.lines.first { $0.hasPrefix("// Ported from ") }
                if provenance.map({ Pattern.matches(#"^// Ported from "# + NSRegularExpression.escapedPattern(for: reference.repository) + #"\S+ — .+$"#, in: $0) }) != true {
                    violations.add("missing provenance", file.path, "has no `// Ported from \(reference.repository)<path> — <its copyright line>`")
                }
                if Self.licence(of: file) != reference.licence {
                    violations.add("wrong licence", file.path, "a file ported from \(module.derivedFrom) is \(reference.licence)")
                }
            }
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }

    @Test("Every licence a header names, and every reference the map names, is in the acknowledgements list")
    func everyLicenceIsAcknowledged() throws {
        var violations = Violations()
        let path = "lib/src/darwin/apps/Acknowledgements.json"
        struct Entry: Decodable { let name: String; let licence: String; let notice: String; let apps: [String] }
        guard let data = try? Data(contentsOf: Repository.root.appendingPathComponent(path)),
              let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else {
            violations.add("acknowledgements", path, "missing or unreadable")
            #expect(violations.isEmpty, "\(violations.report)")
            return
        }
        let listed = Set(entries.map(\.licence))
        for licence in Set(Self.headedFiles.compactMap(Self.licence)) where !listed.contains(licence) {
            violations.add("unacknowledged licence", path, "no entry carries \(licence), which a header names")
        }
        for module in try ModuleMap.load().modules where module.derivedFrom != "none" {
            if let reference = Self.references[module.derivedFrom], !entries.contains(where: { $0.name == reference.acknowledgement }) {
                violations.add("unacknowledged reference", path, "no \(reference.acknowledgement) entry for \(module.target)")
            }
        }
        for entry in entries where entry.notice.isEmpty || entry.apps.isEmpty {
            violations.add("acknowledgements", path, "\(entry.name) has no notice or no app")
        }
        #expect(violations.isEmpty, "\(violations.report)")
    }
}

