import SwiftUI
import LatticeKit

/// PROTOTYPE ONLY (M1): a read-only rendering of a note, showing how the M4
/// CodeMirror editor will look away from the cursor. M4 deletes this file.
struct NoteMockView: View {
    let topic: Topic
    let note: Note

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.md) {
                ForEach(Array(MockMarkdown.blocks(note.body).enumerated()), id: \.offset) { pair in
                    blockView(pair.element)
                }
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(.horizontal, Space.section)
            .padding(.vertical, Space.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(note.title)
        .navigationSubtitle(topic.name)
    }

    @ViewBuilder
    private func blockView(_ block: MockMarkdown.Block) -> some View {
        switch block {
        case .heading(let level, let text):
            inline(text)
                .font(level == 1 ? .largeTitle.bold() : level == 2 ? .title2.bold() : .title3.weight(.semibold))
                .padding(.top, level == 1 ? 0 : Space.sm)
        case .paragraph(let text):
            inline(text).lineSpacing(4)
        case .bullet(let text):
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Text("•").foregroundStyle(.secondary)
                inline(text)
            }
        case .check(let done, let text):
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Image(systemName: done ? "checkmark.square.fill" : "square")
                    .foregroundStyle(done ? Palette.accent : Color.secondary)
                inline(text)
                    .strikethrough(done)
                    .foregroundStyle(done ? Color.secondary : Color.primary)
            }
        case .code(let code):
            Text(code)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .padding(Space.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        case .table(let rows):
            Grid(alignment: .leading, horizontalSpacing: Space.xl, verticalSpacing: Space.sm) {
                ForEach(Array(rows.enumerated()), id: \.offset) { row in
                    GridRow {
                        ForEach(Array(row.element.enumerated()), id: \.offset) { cell in
                            inline(cell.element).fontWeight(row.offset == 0 ? .semibold : .regular)
                        }
                    }
                    if row.offset == 0 { Divider() }
                }
            }
            .padding(Space.md)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.separator))
        }
    }

    /// Inline Markdown (bold, italic, `code`, links); [[wiki-links]] show as links.
    private func inline(_ text: String) -> Text {
        let linked = text.replacing(/\[\[([^\]]+)\]\]/) { match in "[\(match.1)](lattice://note/\(match.1))" }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let attributed = (try? AttributedString(markdown: linked, options: options)) ?? AttributedString(text)
        return Text(attributed)
    }
}

/// PROTOTYPE ONLY: just enough block parsing for NoteMockView.
enum MockMarkdown {
    enum Block: Hashable {
        case heading(Int, String)
        case paragraph(String)
        case bullet(String)
        case check(Bool, String)
        case code(String)
        case table([[String]])
    }

    static func blocks(_ text: String) -> [Block] {
        var blocks: [Block] = []
        var lines = text.components(separatedBy: "\n")[...]
        while let line = lines.popFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("```") {
                var code: [String] = []
                while let next = lines.popFirst(), !next.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(next)
                }
                blocks.append(.code(code.joined(separator: "\n")))
            } else if trimmed.hasPrefix("|") {
                var rows = [cells(trimmed)]
                while let next = lines.first, next.trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    lines.removeFirst()
                    let row = cells(next)
                    let isDivider = row.allSatisfy { cell in cell.allSatisfy { "-: ".contains($0) } }
                    if !isDivider { rows.append(row) }
                }
                blocks.append(.table(rows))
            } else if let level = headingLevel(trimmed) {
                blocks.append(.heading(level, String(trimmed.dropFirst(level + 1))))
            } else if trimmed.hasPrefix("- [ ] ") {
                blocks.append(.check(false, String(trimmed.dropFirst(6))))
            } else if trimmed.lowercased().hasPrefix("- [x] ") {
                blocks.append(.check(true, String(trimmed.dropFirst(6))))
            } else if trimmed.hasPrefix("- ") {
                blocks.append(.bullet(String(trimmed.dropFirst(2))))
            } else {
                blocks.append(.paragraph(trimmed))
            }
        }
        return blocks
    }

    private static func headingLevel(_ line: String) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return hashes
    }

    private static func cells(_ line: String) -> [String] {
        line.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "|"))
            .components(separatedBy: "|")
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
