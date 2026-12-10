// SPDX-License-Identifier: MIT
// SPDX-FileCopyrightText: 2026 iStation contributors

import Foundation
import PresentationAcknowledgements
import Testing

/// The Acknowledgements window and the About panel say what the design's `html/main.html` says, and show
/// what the acknowledgements list and the apps' version carry: the design shows what the backend says.
@Suite struct AcknowledgementsDesignTests {
    /// lib/src/darwin, located from this file (tests/presentation/acknowledgements/AcknowledgementsDesignTests.swift).
    static let package = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let prototype = package.appendingPathComponent("../../documentation/design/darwin/html/main.html")

    /// The committed acknowledgements list.
    static func list() throws -> Data {
        try Data(contentsOf: package.appendingPathComponent("apps/Acknowledgements.json"))
    }

    /// The design's ACKS for one app: each entry's name, licence, copyright line and source.
    static func designed(_ app: String) throws -> [[String]] {
        let text = try String(contentsOf: prototype, encoding: .utf8)
        guard let block = text.components(separatedBy: "\n  \(app): [\n").dropFirst().first?.components(separatedBy: "\n  ]").first else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let row = #"\{ name: '([^']*)', licence: '([^']*)', copyright: '([^']*)', source: '([^']*)' \}"#
        let regex = try NSRegularExpression(pattern: row)
        return regex.matches(in: block, range: NSRange(block.startIndex..., in: block)).map { match in
            (1..<match.numberOfRanges).map { String(block[Range(match.range(at: $0), in: block)!]) }
        }
    }

    /// The design's NOTICES: each entry's notice in full, by name, as the prototype's Full notice shows it.
    static func designedNotices() throws -> [String: String] {
        let text = try String(contentsOf: prototype, encoding: .utf8)
        guard let block = text.components(separatedBy: "\nvar NOTICES = {\n").dropFirst().first?.components(separatedBy: "\n};").first else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let regex = try NSRegularExpression(pattern: #"^  '((?:[^'\\]|\\.)*)': '((?:[^'\\]|\\.)*)',?$"#, options: [.anchorsMatchLines])
        var notices: [String: String] = [:]
        for match in regex.matches(in: block, range: NSRange(block.startIndex..., in: block)) {
            let field = { (index: Int) in unescaped(String(block[Range(match.range(at: index), in: block)!])) }
            notices[field(1)] = field(2)
        }
        return notices
    }

    /// A JavaScript single-quoted string's text: `\n` a new line, `\'` a quote, `\\` a backslash.
    static func unescaped(_ literal: String) -> String {
        var text = "", escaped = false
        for character in literal {
            if escaped {
                text.append(character == "n" ? "\n" : character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else {
                text.append(character)
            }
        }
        return text
    }

    @Test(arguments: ["macOS", "iOS"])
    func eachNoticeIsTheListsInFull(app: String) throws {
        let notices = try Self.designedNotices()
        for entry in try Acknowledgement.list(from: Self.list(), for: app) {
            #expect(notices[entry.name] == entry.notice, "html/main.html's NOTICES doesn't hold \(entry.name)'s notice as the list writes it")
        }
        let design = try String(contentsOf: Self.prototype, encoding: .utf8)
        #expect(design.contains("<summary>\(AcknowledgementsText.fullNotice)</summary><pre class=\"mono cap\""))
        #expect(design.contains(">{{ a.notice }}</pre></details>"))
    }

    /// What reads in the acknowledgements screen's source to show each notice whole.
    static let noticeCode = ["CodeBlock(entry.notice)", "DisclosureGroup(isExpanded: $showsNotice)", "viewModel.showsNotice(of: entry)"]

    /// What cuts a notice short when it sits on the row or anything around the notice's text: a line
    /// limit other than none, a truncation mode, a clip or mask (its parentheses, or a trailing closure),
    /// and a height bound other than `.infinity`.
    static let cuts = [
        #"\.lineLimit\s*\((?!\s*nil\s*\))[^)]*\)"#, #"\.truncationMode\s*\([^)]*\)"#, #"\.(?:clipped|clipShape|mask)\b(?:\s*\([^)]*\))?"#,
        #"\b(?:maxHeight|height)\s*:(?!\s*\.infinity\b)\s*[^,)]+"#,
    ]

    /// One line as the check reads it: its code without comments, and the same with every string's
    /// contents blanked, the two the same length in characters.
    struct CodeLine {
        let code: [Character]
        let masked: String
    }

    /// Each of `text`'s lines as the architecture checks lex Swift: no comment is code — `//` to the line's
    /// end, and `/* … */`, nested and across lines — and a string is `"…"`, `"""…"""` across lines, or a
    /// raw one, `#"…"#` or `#"""…"""#`, which only its quote followed by as many `#` closes; an escape
    /// (`\` in a plain string, `\#` in a raw one) closes none, and a `//` or `/*` inside one starts no comment.
    static func lexed(_ text: String) -> [CodeLine] {
        var commentDepth = 0, multilineHashes: Int?
        return text.components(separatedBy: "\n").map { line in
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
            func step(quoteCount: Int, hashCount: Int) -> (closes: Bool, length: Int) {
                if quotes(at: index, quoteCount), hashes(from: index + quoteCount) >= hashCount { return (true, quoteCount + hashCount) }
                if characters[index] == "\\", hashes(from: index + 1) >= hashCount { return (false, hashCount + 2) }
                return (false, 1)
            }
            while index < characters.count {
                let character = characters[index], next = index + 1 < characters.count ? characters[index + 1] : nil
                if commentDepth > 0 {
                    if character == "/", next == "*" {
                        commentDepth += 1
                        index += 2
                    } else if character == "*", next == "/" {
                        commentDepth -= 1
                        index += 2
                    } else {
                        index += 1
                    }
                } else if let hashCount = multilineHashes {
                    let (closes, length) = step(quoteCount: 3, hashCount: hashCount)
                    if closes { multilineHashes = nil }
                    keep(length, blank: !closes)
                } else if let hashCount = singleLineHashes {
                    let (closes, length) = step(quoteCount: 1, hashCount: hashCount)
                    if closes { singleLineHashes = nil }
                    keep(length, blank: !closes)
                } else if character == "/", next == "/" {
                    break
                } else if character == "/", next == "*" {
                    commentDepth = 1
                    index += 2
                } else if character == "#" || character == "\"", case let hashCount = hashes(from: index), quotes(at: index + hashCount, 1) {
                    if quotes(at: index + hashCount, 3) {
                        multilineHashes = hashCount
                        keep(hashCount + 3, blank: false)
                    } else {
                        singleLineHashes = hashCount
                        keep(hashCount + 1, blank: false)
                    }
                } else {
                    keep(1, blank: false)
                }
            }
            return CodeLine(code: code, masked: String(masked))
        }
    }

    /// `lines` without their previews: each `#Preview`, from its line to the brace that closes it, blank.
    /// Whatever else the file declares, before the previews or after them, stays.
    static func withoutPreviews(_ lines: [CodeLine]) -> [CodeLine] {
        var depth: Int?
        return lines.map { line in
            if depth == nil, line.masked.trimmingCharacters(in: .whitespaces).hasPrefix("#Preview") { depth = 0 }
            guard var open = depth else { return line }
            var opened = open > 0
            for character in line.masked where character == "{" || character == "}" {
                open += character == "{" ? 1 : -1
                opened = true
            }
            depth = opened && open <= 0 ? nil : open
            return CodeLine(code: [], masked: "")
        }
    }

    /// A conditional-compilation directive: `#if` or `#elseif` with its condition, `#else` or `#endif`.
    enum Directive: Equatable {
        case `if`(String), elseif(String), `else`, endif
    }

    /// The directive a line's masked code is, if it is one: the word, then whatever follows it — after a
    /// space, a tab or a parenthesis (`#if(DEBUG)`, `#elseif(os(macOS))`) — as its condition.
    static func directive(_ masked: String) -> Directive? {
        let trimmed = masked.trimmingCharacters(in: .whitespaces)
        if let found = captures(#"^#(if|elseif)\b\s*(.*)$"#, in: trimmed).first {
            let condition = (found[1] ?? "").trimmingCharacters(in: .whitespaces)
            return found[0] == "if" ? .if(condition) : .elseif(condition)
        }
        guard let word = captures(#"^#(else|endif)\b"#, in: trimmed).first?[0] else { return nil }
        return word == "else" ? .else : .endif
    }

    /// Each match of `pattern` in `text`: its groups, nil for one that took no part.
    static func captures(_ pattern: String, in text: String) -> [[String?]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
        }
    }

    /// Each match of `pattern` in `line`'s masked code, read back from the code at the same place.
    static func matches(_ pattern: String, in line: CodeLine) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let masked = line.masked
        return regex.matches(in: masked, range: NSRange(masked.startIndex..., in: masked)).compactMap { match in
            guard let range = Range(match.range, in: masked) else { return nil }
            let lower = masked.distance(from: masked.startIndex, to: range.lowerBound)
            let upper = masked.distance(from: masked.startIndex, to: range.upperBound)
            return String(line.code[lower..<upper])
        }
    }

    /// What keeps the acknowledgements screen from showing every notice whole, in every app (ADR 0014
    /// §4), read from the view's and `CodeBlock`'s source line by line, as the architecture checks read it
    /// — comments and previews aside, strings blanked: the row not reading the notice itself into a
    /// `CodeBlock` under its disclosure, or doing so only under an `#if` (an `#elseif` or `#else` branch
    /// too), which drops it from some app or build; anything in either file, outside its previews, that cuts
    /// a notice short (`cuts`) — the screen's, around the row or on it, and the disclosure's and the
    /// block's own, whether declared before the previews or after them; and `CodeBlock` not giving its
    /// text `.lineLimit(nil)`, which lifts any limit an ancestor sets through the environment. A cut
    /// written across lines, a run-time `if` or a value worked out at run time is review's.
    static func noticeViolations(view: String, codeBlock: String) -> [String] {
        var violations: [String] = [], conditions: [(condition: String, inElse: Bool)] = [], read: Set<String> = []
        let viewLines = withoutPreviews(lexed(view)), blockLines = withoutPreviews(lexed(codeBlock))
        for line in viewLines {
            switch directive(line.masked) {
            case .if(let condition):
                conditions.append((condition, false))
            case .elseif(let condition):
                if !conditions.isEmpty { conditions[conditions.count - 1] = (condition, false) }
            case .else:
                if !conditions.isEmpty { conditions[conditions.count - 1].inElse = true }
            case .endif:
                _ = conditions.popLast()
            case nil:
                for piece in noticeCode where line.masked.contains(piece) {
                    read.insert(piece)
                    if let frame = conditions.last {
                        violations.append("\(piece) sits under #if \(frame.condition)\(frame.inElse ? "'s #else" : ""): every app shows every notice")
                    }
                }
            }
        }
        violations += noticeCode.filter { !read.contains($0) }.map { "the acknowledgements screen doesn't read \($0)" }
        for (name, lines) in [("AcknowledgementsView.swift", viewLines), ("DetailsDisclosure.swift", blockLines)] {
            for line in lines {
                for cut in cuts {
                    for found in matches(cut, in: line) {
                        violations.append("\(name) cuts a notice short with \(found.trimmingCharacters(in: .whitespaces))")
                    }
                }
            }
        }
        let code = blockLines.map(\.masked).joined(separator: "\n")
        guard let block = code.components(separatedBy: "public struct CodeBlock").dropFirst().first?.components(separatedBy: "\n}").first else {
            return violations + ["no CodeBlock found to read"]
        }
        if Self.liftedLimit(in: block) == nil {
            violations.append("CodeBlock doesn't lift a line limit set around it: give its text .lineLimit(nil)")
        }
        return violations
    }

    /// Where `CodeBlock`'s body, lexed (`lexed(_:)`: comments dropped, strings blanked), gives its text
    /// `.lineLimit(nil)`.
    static func liftedLimit(in block: String) -> Range<String.Index>? {
        block.range(of: #"\.lineLimit\s*\(\s*nil\s*\)"#, options: .regularExpression)
    }

    /// The acknowledgements screen shows each entry's notice, whole (ADR 0014 §4): its row reads the
    /// notice itself, not only the copyright line, in every app and build, and nothing cuts it short.
    @Test func theScreenShowsEachNoticeInFull() throws {
        let view = try String(contentsOf: Self.package.appendingPathComponent("sour" + "ce/presentation/acknowledgements/Views/AcknowledgementsView.swift"), encoding: .utf8)
        let codeBlock = try String(contentsOf: Self.package.appendingPathComponent("sour" + "ce/presentation/styles/Components/DetailsDisclosure.swift"), encoding: .utf8)
        #expect(Self.noticeViolations(view: view, codeBlock: codeBlock).isEmpty, "\(Self.noticeViolations(view: view, codeBlock: codeBlock))")
        // Planted: the notice shown in the Mac app alone, or cut short — by a line limit on the block or
        // on anything around it, a truncation mode, or a frame that clips it.
        let shown = "                    CodeBlock(entry.notice)\n"
        try #require(view.components(separatedBy: shown).count == 2, "AcknowledgementsView no longer holds the line the plants change")
        let macOnly = view.replacingOccurrences(of: shown, with: "                    #if os(macOS)\n" + shown + "                    #endif /* every app but the iPhone's */\n")
        #expect(Self.noticeViolations(view: macOnly, codeBlock: codeBlock) == ["CodeBlock(entry.notice) sits under #if os(macOS): every app shows every notice"])
        let cut = view.replacingOccurrences(of: shown, with: shown + "                        .lineLimit(3)\n")
        #expect(Self.noticeViolations(view: cut, codeBlock: codeBlock) == ["AcknowledgementsView.swift cuts a notice short with .lineLimit(3)"])
        let truncated = view.replacingOccurrences(of: shown, with: shown + "                        .truncationMode(.tail)\n")
        #expect(Self.noticeViolations(view: truncated, codeBlock: codeBlock) == ["AcknowledgementsView.swift cuts a notice short with .truncationMode(.tail)"])
        let clipped = view.replacingOccurrences(of: shown, with: shown + "                        .frame(maxHeight: 40)\n                        .clipped()\n")
        #expect(Self.noticeViolations(view: clipped, codeBlock: codeBlock) == [
            "AcknowledgementsView.swift cuts a notice short with maxHeight: 40", "AcknowledgementsView.swift cuts a notice short with .clipped()",
        ])
        let row = "                            ))\n                        }\n"
        try #require(view.components(separatedBy: row).count == 2, "AcknowledgementsView no longer holds the row the plant limits")
        let limitedRow = view.replacingOccurrences(of: row, with: "                            ))\n                            .lineLimit(2)\n                        }\n")
        #expect(Self.noticeViolations(view: limitedRow, codeBlock: codeBlock) == ["AcknowledgementsView.swift cuts a notice short with .lineLimit(2)"])
        // CodeBlock lifts any line limit set around it, so no screen's can reach its text.
        let lifted = "            .lineLimit(nil)\n"
        try #require(codeBlock.components(separatedBy: lifted).count == 2, "CodeBlock doesn't set .lineLimit(nil) on its text")
        #expect(Self.noticeViolations(view: view, codeBlock: codeBlock.replacingOccurrences(of: lifted, with: "            .lineLimit(3)\n")) == [
            "DetailsDisclosure.swift cuts a notice short with .lineLimit(3)", "CodeBlock doesn't lift a line limit set around it: give its text .lineLimit(nil)",
        ])
        #expect(Self.noticeViolations(view: view, codeBlock: codeBlock.replacingOccurrences(of: lifted, with: "")) == [
            "CodeBlock doesn't lift a line limit set around it: give its text .lineLimit(nil)",
        ])
        // A directive a parenthesis or a tab follows is one; an #elseif names its own condition.
        let parenthesized = view.replacingOccurrences(of: shown, with: "                    #if(DEBUG)\n" + shown + "                    #endif\n")
        #expect(Self.noticeViolations(view: parenthesized, codeBlock: codeBlock) == ["CodeBlock(entry.notice) sits under #if (DEBUG): every app shows every notice"])
        for (elseif, condition) in [("#elseif(os(macOS))", "(os(macOS))"), ("#elseif\tos(macOS)", "os(macOS)")] {
            let branch = view.replacingOccurrences(of: shown, with: "                    #if os(iOS)\n                    EmptyView()\n                    \(elseif)\n" + shown + "                    #endif\n")
            #expect(Self.noticeViolations(view: branch, codeBlock: codeBlock) == ["CodeBlock(entry.notice) sits under #if \(condition): every app shows every notice"], "\(elseif)")
        }
        // A mask with a trailing closure clips as one with parentheses does.
        let masked = view.replacingOccurrences(of: shown, with: shown + "                        .mask { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom) }\n")
        #expect(Self.noticeViolations(view: masked, codeBlock: codeBlock) == ["AcknowledgementsView.swift cuts a notice short with .mask"])
        // What the file declares after its previews is read too: a wrapper that bounds and clips the notice.
        let wrapped = view.replacingOccurrences(of: shown, with: "                    NoticeBox {\n" + shown + "                    }\n")
            + "\nprivate struct NoticeBox<Content: View>: View {\n    @ViewBuilder let content: Content\n    var body: some View {\n"
            + "        content\n            .frame(maxHeight: 120)\n            .clipped()\n    }\n}\n"
        #expect(Self.noticeViolations(view: wrapped, codeBlock: codeBlock) == [
            "AcknowledgementsView.swift cuts a notice short with maxHeight: 120", "AcknowledgementsView.swift cuts a notice short with .clipped()",
        ])
        // A block comment is no code: the notice read, or the limit lifted, only inside one is not.
        let commentedOut = view.replacingOccurrences(of: shown, with: "                    /*\n" + shown + "                    */\n                    Text(entry.copyright ?? \"\")\n")
        #expect(Self.noticeViolations(view: commentedOut, codeBlock: codeBlock) == ["the acknowledgements screen doesn't read CodeBlock(entry.notice)"])
        #expect(Self.noticeViolations(view: view, codeBlock: codeBlock.replacingOccurrences(of: lifted, with: "            /* .lineLimit(nil) */\n")) == [
            "CodeBlock doesn't lift a line limit set around it: give its text .lineLimit(nil)",
        ])
    }

    @Test(arguments: ["macOS", "iOS"])
    func eachNoticeShowsWhatTheDesignDraws(app: String) throws {
        let shown = try Acknowledgement.list(from: Self.list(), for: app).map { [$0.name, $0.licence, $0.copyright ?? "", $0.source.absoluteString] }
        #expect(shown == (try Self.designed(app)))
        #expect(shown.count == (app == "macOS" ? 6 : 2))
    }

    @Test func aCopyrightLineIsTheNoticesFirst() {
        let notice = "MIT License\n\n  Copyright (c) 2026 Somebody  \nCopyright (c) 2027 Somebody else"
        let entry = Acknowledgement(name: "A", licence: "MIT", notice: notice, source: URL(fileURLWithPath: "/a"))
        #expect(entry.copyright == "Copyright (c) 2026 Somebody")
        let bare = Acknowledgement(name: "B", licence: "MIT", notice: "No notice line here", source: URL(fileURLWithPath: "/b"))
        #expect(bare.copyright == nil)
    }

    @Test func theWindowsWordsAreTheDesigns() throws {
        let design = try String(contentsOf: Self.prototype, encoding: .utf8)
        for word in [
            "aria-label=\"\(AcknowledgementsText.title)\"", ">\(AcknowledgementsText.title)</span>",
            ">\(AcknowledgementsText.viewTheSource) <span class=\"cap\">\(AcknowledgementsText.opensInYourBrowser)</span></a>",
            ">\(AcknowledgementsText.footnote)</p>", ">\(AcknowledgementsText.menuItem)</button>",
            "<summary>\(AcknowledgementsText.fullNotice)</summary>",
        ] {
            #expect(design.contains(word), "html/main.html doesn't say \(word)")
        }
    }

    @Test func aboutSaysTheVersionTheBundleGives() {
        let about = About(info: ["CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "2"], isPersonalBuild: false)
        #expect(about.versionLine == "Version 0.1.0 (2)")
        #expect(about.routine == "App Store build")
        #expect(about.credits == "App Store build\nPlays PS1 games. PS2 games come in a later version.")
        let personal = About(version: "0.1.0", build: "2", isPersonalBuild: true)
        #expect(personal.routine == "Personal build: never distributed")
        let unknown = About(info: [:], isPersonalBuild: false)
        #expect(unknown.versionLine == "Version Unknown (Unknown)")
    }

    @Test func aboutsWordsAreTheDesigns() throws {
        let design = try String(contentsOf: Self.prototype, encoding: .utf8)
        // The version line in the design's shape, from the version and build the design draws.
        let drawn = try #require(design.range(of: #"version: 'Version ([^ ']+) \(([^)']+)\)'"#, options: .regularExpression).map { String(design[$0]) })
        let parts = drawn.dropFirst("version: 'Version ".count).dropLast(2).components(separatedBy: " (")
        #expect(drawn == "version: '\(About(version: parts[0], build: parts[1], isPersonalBuild: false).versionLine)'")
        let personal = About(version: "", build: "", isPersonalBuild: true), store = About(version: "", build: "", isPersonalBuild: false)
        #expect(design.contains("routine: personal ? '\(personal.routine)' : '\(store.routine)'"))
        #expect(design.contains(">\(About.plays)</p>"))
        #expect(design.contains("aria-label=\"\(About.menuItem)\""))
        #expect(design.contains(">\(About.name)</div>"))
    }
}
