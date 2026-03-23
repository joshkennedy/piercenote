import SwiftUI

/// Renders markdown content as formatted text using AttributedString.
struct MarkdownContentView: View {
    let content: String

    var body: some View {
        if let attributed = parseMarkdown(content) {
            Text(attributed)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // Fallback to raw text if markdown parsing fails
            Text(content)
                .font(.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func parseMarkdown(_ text: String) -> AttributedString? {
        var options = AttributedString.MarkdownParsingOptions()
        options.interpretedSyntax = .inlineOnlyPreservingWhitespace
        // Use inline parsing which handles bold, italic, code, links
        // and preserves the whitespace/newlines for block structure
        guard var result = try? AttributedString(markdown: text, options: options) else {
            return nil
        }
        result.font = .body
        return result
    }
}
