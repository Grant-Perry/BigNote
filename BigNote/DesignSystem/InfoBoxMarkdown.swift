//
//  InfoBoxMarkdown.swift
//  BigNote
//

import SwiftUI

struct InfoBoxMarkdown: View {
    let text: String

    private var paragraphs: [String] {
        text
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                renderParagraph(paragraph)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func renderParagraph(_ paragraph: String) -> some View {
        if let headerRange = leadingHeaderRange(in: paragraph) {
            let headerRaw = String(paragraph[headerRange])
                .replacingOccurrences(of: "**", with: "")
            let remainder = String(paragraph[headerRange.upperBound...])
            Text("\(Text(headerRaw).font(.subheadline.weight(.heavy)).foregroundStyle(Color.bigNoteGold))\(parseInline(remainder))")
        } else {
            Text(parseInline(paragraph))
        }
    }

    private func leadingHeaderRange(in text: String) -> Range<String.Index>? {
        guard text.hasPrefix("**") else { return nil }
        let afterStart = text.index(text.startIndex, offsetBy: 2)
        guard let closing = text.range(of: ":**", range: afterStart..<text.endIndex) else {
            return nil
        }
        return text.startIndex..<closing.upperBound
    }

    private func parseInline(_ input: String) -> AttributedString {
        var result = AttributedString()
        var cursor = input.startIndex

        while cursor < input.endIndex {
            if input[cursor...].hasPrefix("**"),
               let start = input.index(cursor, offsetBy: 2, limitedBy: input.endIndex),
               let end = input.range(of: "**", range: start..<input.endIndex) {
                var segment = AttributedString(String(input[start..<end.lowerBound]))
                segment.font = .subheadline.weight(.bold)
                segment.foregroundColor = Color.white.opacity(0.94)
                result.append(segment)
                cursor = end.upperBound
            } else if input[cursor...].hasPrefix("*"),
                      let start = input.index(cursor, offsetBy: 1, limitedBy: input.endIndex),
                      let end = input.range(of: "*", range: start..<input.endIndex) {
                var segment = AttributedString(String(input[start..<end.lowerBound]))
                segment.font = .subheadline.italic()
                segment.foregroundColor = Color.white.opacity(0.86)
                result.append(segment)
                cursor = end.upperBound
            } else {
                let nextBold = input.range(of: "**", range: cursor..<input.endIndex)?.lowerBound
                let nextItalic = input.range(of: "*", range: cursor..<input.endIndex)?.lowerBound
                let nextMarker = [nextBold, nextItalic].compactMap { $0 }.min() ?? input.endIndex
                let safeEnd = nextMarker == cursor ? input.index(after: cursor) : nextMarker
                var segment = AttributedString(String(input[cursor..<safeEnd]))
                segment.font = .subheadline.weight(.medium)
                segment.foregroundColor = Color.white.opacity(0.78)
                result.append(segment)
                cursor = safeEnd
            }
        }

        return result
    }
}
