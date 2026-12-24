import Foundation

nonisolated enum MarkdownBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case listItem(indent: Int, marker: String, text: String)
    case quote(String)
    case code(language: String, text: String)
    case table([[String]])
    case divider
}

/// Splits model output into the few block types small models actually produce.
/// Unfinished input is expected: a code fence that is still streaming is shown as code.
nonisolated struct MarkdownParser {
    private let lines: [String]
    private var index = 0
    private var blocks: [MarkdownBlock] = []
    private var paragraph: [String] = []

    private init(_ text: String) {
        lines = text.components(separatedBy: .newlines)
    }

    static func blocks(in text: String) -> [MarkdownBlock] {
        var parser = MarkdownParser(text)
        return parser.parse()
    }

    /// Text without Markdown syntax or code, for reading aloud.
    static func spokenText(in text: String) -> String {
        blocks(in: text).compactMap { block in
            switch block {
            case .heading(_, let text), .paragraph(let text), .listItem(_, _, let text), .quote(let text):
                String(inline(text).characters)
            case .table(let rows):
                rows.map { $0.joined(separator: ", ") }.joined(separator: ".\n")
            case .code, .divider:
                nil
            }
        }
        .joined(separator: "\n")
    }

    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    private mutating func parse() -> [MarkdownBlock] {
        while index < lines.count {
            if parseCode() || parseTable() { continue }
            parseLine(lines[index])
            index += 1
        }
        finishParagraph()
        return blocks
    }

    private mutating func finishParagraph() {
        guard !paragraph.isEmpty else { return }
        blocks.append(.paragraph(paragraph.joined(separator: "\n")))
        paragraph = []
    }

    private mutating func append(_ block: MarkdownBlock) {
        finishParagraph()
        blocks.append(block)
    }

    private mutating func parseCode() -> Bool {
        let opening = lines[index]
        let trimmed = opening.trimmingCharacters(in: .whitespaces)
        // Backticks after the opening ones mean code within a line, not a block.
        guard trimmed.hasPrefix("```"), !trimmed.drop(while: { $0 == "`" }).contains("`") else { return false }

        let indent = opening.prefix { $0 == " " }.count
        var code: [String] = []
        index += 1
        while index < lines.count {
            let line = lines[index]
            index += 1
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { break }
            let extraIndent = min(indent, line.prefix { $0 == " " }.count)
            code.append(String(line.dropFirst(extraIndent)))
        }
        append(.code(language: String(trimmed.drop { $0 == "`" }), text: code.joined(separator: "\n")))
        return true
    }

    private mutating func parseTable() -> Bool {
        guard index + 1 < lines.count,
              let header = Self.tableCells(lines[index]),
              let separator = Self.tableCells(lines[index + 1]),
              separator.allSatisfy({ $0.contains("-") && $0.allSatisfy { "-: ".contains($0) } }) else { return false }

        var rows = [header]
        index += 2
        while index < lines.count, let cells = Self.tableCells(lines[index]) {
            rows.append(Array((cells + Array(repeating: "", count: header.count)).prefix(header.count)))
            index += 1
        }
        append(.table(rows))
        return true
    }

    private static func tableCells(_ line: String) -> [String]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("|"), trimmed.count > 1 else { return nil }
        return trimmed
            .trimmingCharacters(in: CharacterSet(charactersIn: "|"))
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private mutating func parseLine(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        // A lone marker is a list item whose text has not arrived yet.
        if trimmed.isEmpty || ["-", "*", "+"].contains(trimmed) {
            finishParagraph()
        } else if let heading = Self.heading(trimmed) {
            append(heading)
        } else if Self.isDivider(trimmed) {
            append(.divider)
        } else if trimmed.hasPrefix(">") {
            append(.quote(trimmed.dropFirst().trimmingCharacters(in: .whitespaces)))
        } else if let item = Self.listItem(line) {
            append(item)
        } else if paragraph.isEmpty, line.hasPrefix("  "), case .listItem(let indent, let marker, let text) = blocks.last {
            blocks[blocks.count - 1] = .listItem(indent: indent, marker: marker, text: "\(text)\n\(trimmed)")
        } else {
            paragraph.append(trimmed)
        }
    }

    private static func heading(_ line: String) -> MarkdownBlock? {
        let level = line.prefix { $0 == "#" }.count
        let rest = line.dropFirst(level)
        guard (1...6).contains(level), rest.first == " " else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        // Closing marks need a space before them, so "What is C#" keeps its name.
        if let end = text.range(of: " #+$", options: .regularExpression) { text.removeSubrange(end) }
        return .heading(level: level, text: text)
    }

    private static func isDivider(_ line: String) -> Bool {
        guard line.count >= 3, let mark = line.first, "-*_".contains(mark) else { return false }
        return line.allSatisfy { $0 == mark }
    }

    private static func listItem(_ line: String) -> MarkdownBlock? {
        let leading = line.prefix { $0 == " " || $0 == "\t" }
        let content = line.dropFirst(leading.count)
        guard let space = content.firstIndex(of: " ") else { return nil }
        let marker = content[..<space]
        let text = content[space...].trimmingCharacters(in: .whitespaces)
        let indent = leading.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) } / 2

        if ["-", "*", "+", "•"].contains(marker) {
            return .listItem(indent: indent, marker: "•", text: text)
        }
        guard let last = marker.last, last == "." || last == ")",
              (2...4).contains(marker.count), marker.dropLast().allSatisfy(\.isNumber) else { return nil }
        return .listItem(indent: indent, marker: "\(marker.dropLast()).", text: text)
    }
}
