import SwiftUI

/// Presentation only: detect web links without parsing Markdown or changing stored text.
enum NoteLinkFormatter {
    static func format(_ source: String) -> AttributedString {
        var result = AttributedString(source)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return result }
        for match in detector.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
            guard let url = match.url, ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  let range = Range(match.range, in: source),
                  let lower = AttributedString.Index(range.lowerBound, within: result),
                  let upper = AttributedString.Index(range.upperBound, within: result) else { continue }
            result[lower..<upper].link = url
            result[lower..<upper].foregroundColor = Color.indigo
            result[lower..<upper].underlineStyle = .single
        }
        return result
    }
}

struct NoteTextView: View {
    let text: String
    @State private var renderedSource: String?
    @State private var rendered = AttributedString()

    var body: some View {
        Text(renderedSource == text ? rendered : AttributedString(text))
            .tint(.indigo)
            .textSelection(.enabled)
            .task(id: text) {
                // Large notes are formatted off the UI thread; no page/network fetch.
                let formatted = await Task.detached(priority: .userInitiated) {
                    NoteLinkFormatter.format(text)
                }.value
                guard !Task.isCancelled else { return }
                rendered = formatted
                renderedSource = text
            }
    }
}
