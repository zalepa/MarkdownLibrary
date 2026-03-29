//
//  MarkdownRendererView.swift
//  MarkdownLibrary
//
//  Created by George Zalepa on 3/16/26.
//

import SwiftUI

// MARK: - Block Parser

/// Represents a single block-level element parsed from Markdown.
enum MarkdownBlock: Identifiable {
    case heading(level: Int, text: String)
    case paragraph(text: String)
    case codeBlock(language: String?, code: String)
    case blockquote(text: String)
    case unorderedList(items: [String])
    case orderedList(items: [String])
    case horizontalRule
    case image(alt: String, url: String)

    var id: String {
        switch self {
        case .heading(let level, let text):
            return "h\(level)-\(text.hashValue)"
        case .paragraph(let text):
            return "p-\(text.hashValue)"
        case .codeBlock(_, let code):
            return "code-\(code.hashValue)"
        case .blockquote(let text):
            return "bq-\(text.hashValue)"
        case .unorderedList(let items):
            return "ul-\(items.hashValue)"
        case .orderedList(let items):
            return "ol-\(items.hashValue)"
        case .horizontalRule:
            return "hr-\(UUID().uuidString)"
        case .image(let alt, let url):
            return "img-\(alt.hashValue)-\(url.hashValue)"
        }
    }
}

/// Parses raw Markdown text into an array of block-level elements.
struct MarkdownParser {
    static func parse(_ markdown: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        let lines = markdown.components(separatedBy: "\n")
        var index = 0

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Blank line — skip
            if trimmed.isEmpty {
                index += 1
                continue
            }

            // Horizontal rule
            if isHorizontalRule(trimmed) {
                blocks.append(.horizontalRule)
                index += 1
                continue
            }

            // Heading (ATX-style: # through ######)
            if let heading = parseHeading(trimmed) {
                blocks.append(heading)
                index += 1
                continue
            }

            // Fenced code block
            if trimmed.hasPrefix("```") {
                let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                index += 1
                while index < lines.count {
                    if lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        index += 1
                        break
                    }
                    codeLines.append(lines[index])
                    index += 1
                }
                blocks.append(.codeBlock(
                    language: language.isEmpty ? nil : language,
                    code: codeLines.joined(separator: "\n")
                ))
                continue
            }

            // Image (standalone line: ![alt](url))
            if let imageBlock = parseImage(trimmed) {
                blocks.append(imageBlock)
                index += 1
                continue
            }

            // Blockquote
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let l = lines[index].trimmingCharacters(in: .whitespaces)
                    if l.hasPrefix(">") {
                        let content = String(l.dropFirst()).trimmingCharacters(in: .whitespaces)
                        quoteLines.append(content)
                    } else if l.isEmpty {
                        break
                    } else {
                        break
                    }
                    index += 1
                }
                blocks.append(.blockquote(text: quoteLines.joined(separator: "\n")))
                continue
            }

            // Unordered list
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
                var items: [String] = []
                while index < lines.count {
                    let l = lines[index].trimmingCharacters(in: .whitespaces)
                    if l.hasPrefix("- ") || l.hasPrefix("* ") || l.hasPrefix("+ ") {
                        items.append(String(l.dropFirst(2)))
                    } else if l.isEmpty {
                        break
                    } else {
                        // Continuation line — append to last item
                        if !items.isEmpty {
                            items[items.count - 1] += " " + l
                        }
                    }
                    index += 1
                }
                blocks.append(.unorderedList(items: items))
                continue
            }

            // Ordered list
            if let _ = trimmed.range(of: #"^\d+\.\s"#, options: .regularExpression) {
                var items: [String] = []
                while index < lines.count {
                    let l = lines[index].trimmingCharacters(in: .whitespaces)
                    if let range = l.range(of: #"^\d+\.\s"#, options: .regularExpression) {
                        items.append(String(l[range.upperBound...]))
                    } else if l.isEmpty {
                        break
                    } else {
                        if !items.isEmpty {
                            items[items.count - 1] += " " + l
                        }
                    }
                    index += 1
                }
                blocks.append(.orderedList(items: items))
                continue
            }

            // Default: paragraph (collect consecutive non-blank lines)
            var paragraphLines: [String] = []
            while index < lines.count {
                let l = lines[index].trimmingCharacters(in: .whitespaces)
                if l.isEmpty { break }
                // Stop if the next line starts a new block
                if isHorizontalRule(l) { break }
                if parseHeading(l) != nil { break }
                if l.hasPrefix("```") { break }
                if l.hasPrefix(">") { break }
                if l.hasPrefix("- ") || l.hasPrefix("* ") || l.hasPrefix("+ ") { break }
                if l.range(of: #"^\d+\.\s"#, options: .regularExpression) != nil { break }
                paragraphLines.append(l)
                index += 1
            }
            if !paragraphLines.isEmpty {
                blocks.append(.paragraph(text: paragraphLines.joined(separator: " ")))
            }
        }

        return blocks
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: " ", with: "")
        if stripped.count >= 3 {
            if stripped.allSatisfy({ $0 == "-" }) { return true }
            if stripped.allSatisfy({ $0 == "*" }) { return true }
            if stripped.allSatisfy({ $0 == "_" }) { return true }
        }
        return false
    }

    private static func parseHeading(_ line: String) -> MarkdownBlock? {
        var level = 0
        for char in line {
            if char == "#" { level += 1 } else { break }
        }
        guard level >= 1 && level <= 6 else { return nil }
        guard line.count > level && line[line.index(line.startIndex, offsetBy: level)] == " " else { return nil }
        let text = String(line.dropFirst(level + 1)).trimmingCharacters(in: .whitespaces)
        return .heading(level: level, text: text)
    }

    /// Extracts heading entries (with their block index) for building a table of contents.
    static func headings(from markdown: String) -> [(index: Int, level: Int, text: String)] {
        let blocks = parse(markdown)
        var result: [(index: Int, level: Int, text: String)] = []
        for (i, block) in blocks.enumerated() {
            if case .heading(let level, let text) = block {
                result.append((index: i, level: level, text: text))
            }
        }
        return result
    }

    private static func parseImage(_ line: String) -> MarkdownBlock? {
        // Match ![alt](url)
        guard let match = line.range(of: #"^!\[([^\]]*)\]\(([^)]+)\)$"#, options: .regularExpression) else {
            return nil
        }
        let matchedString = String(line[match])
        // Extract alt text and URL
        if let altStart = matchedString.firstIndex(of: "["),
           let altEnd = matchedString.firstIndex(of: "]"),
           let urlStart = matchedString.firstIndex(of: "("),
           let urlEnd = matchedString.lastIndex(of: ")") {
            let alt = String(matchedString[matchedString.index(after: altStart)..<altEnd])
            let url = String(matchedString[matchedString.index(after: urlStart)..<urlEnd])
            return .image(alt: alt, url: url)
        }
        return nil
    }
}

// MARK: - Markdown Renderer View

struct MarkdownRendererView: View {
    let markdown: String
    var useSerif: Bool = true
    var textSize: Double = 17
    @Binding var scrollTarget: Int?

    private var fontDesign: Font.Design {
        useSerif ? .serif : .default
    }

    /// Scale factor relative to the default body size of 17pt.
    private var scale: Double {
        textSize / 17.0
    }

    private var blocks: [MarkdownBlock] {
        MarkdownParser.parse(markdown)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                        blockView(for: block)
                            .id(index)
                    }
                }
                .padding(.horizontal, 40)
                .padding(.vertical, 32)
            }
            .onChange(of: scrollTarget) { _, target in
                if let target {
                    withAnimation {
                        proxy.scrollTo(target, anchor: .top)
                    }
                    scrollTarget = nil
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func blockView(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            headingView(level: level, text: text)

        case .paragraph(let text):
            Text(makeAttributedString(from: text))
                .font(.system(size: textSize, design: fontDesign))
                .foregroundStyle(.primary)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)

        case .codeBlock(_, let code):
            codeBlockView(code: code)

        case .blockquote(let text):
            blockquoteView(text: text)

        case .unorderedList(let items):
            unorderedListView(items: items)

        case .orderedList(let items):
            orderedListView(items: items)

        case .horizontalRule:
            Divider()
                .padding(.vertical, 8)

        case .image(let alt, _):
            // Show alt text as a placeholder since we can't load arbitrary URLs easily
            Text(alt.isEmpty ? "Image" : alt)
                .font(.caption)
                .foregroundStyle(.secondary)
                .italic()
        }
    }

    // MARK: - Heading

    @ViewBuilder
    private func headingView(level: Int, text: String) -> some View {
        let font: Font = switch level {
        case 1: .system(size: 32 * scale, weight: .bold, design: fontDesign)
        case 2: .system(size: 26 * scale, weight: .bold, design: fontDesign)
        case 3: .system(size: 22 * scale, weight: .semibold, design: fontDesign)
        case 4: .system(size: 18 * scale, weight: .semibold, design: fontDesign)
        case 5: .system(size: 16 * scale, weight: .medium, design: fontDesign)
        default: .system(size: 14 * scale, weight: .medium, design: fontDesign)
        }

        Text(makeAttributedString(from: text))
            .font(font)
            .foregroundStyle(.primary)
            .padding(.top, level <= 2 ? 12 : 6)
    }

    // MARK: - Code Block

    private func codeBlockView(code: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(code)
                .font(.system(size: textSize * 0.85, design: .monospaced))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.quaternary)
        )
    }

    // MARK: - Blockquote

    private func blockquoteView(text: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(.tint)
                .frame(width: 4)

            Text(makeAttributedString(from: text))
                .font(.system(size: textSize, design: fontDesign))
                .foregroundStyle(.secondary)
                .italic()
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Lists

    private func unorderedListView(items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\u{2022}")
                        .font(.system(size: textSize, design: fontDesign))
                        .foregroundStyle(.secondary)
                    Text(makeAttributedString(from: item))
                        .font(.system(size: textSize, design: fontDesign))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, 8)
    }

    private func orderedListView(items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(index + 1).")
                        .font(.system(size: textSize, design: fontDesign))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 24, alignment: .trailing)
                    Text(makeAttributedString(from: item))
                        .font(.system(size: textSize, design: fontDesign))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, 8)
    }

    // MARK: - Inline Markdown via AttributedString

    /// Converts inline Markdown (bold, italic, code, links) using Foundation's
    /// AttributedString parser — SwiftUI's Text renders these correctly.
    private func makeAttributedString(from text: String) -> AttributedString {
        do {
            var options = AttributedString.MarkdownParsingOptions()
            options.interpretedSyntax = .inlineOnlyPreservingWhitespace
            return try AttributedString(markdown: text, options: options)
        } catch {
            return AttributedString(text)
        }
    }
}
