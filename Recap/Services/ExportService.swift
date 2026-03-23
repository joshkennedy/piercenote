import Foundation
import SwiftData
import AppKit

/// Handles exporting outputs and batch export to disk.
enum ExportService {

    /// Export a single output's content to a file.
    static func exportOutput(_ output: Output, to directory: URL) -> URL? {
        guard let content = output.content else { return nil }

        let fileName = buildFileName(output: output)
        let fileURL = directory.appendingPathComponent(fileName)

        do {
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            return fileURL
        } catch {
            return nil
        }
    }

    /// Batch export all complete outputs for a recording.
    static func batchExport(recording: Recording, to directory: URL) -> [URL] {
        let recordingDir = directory.appendingPathComponent(sanitizeFileName(recording.fileName))

        // Create directory for this recording
        try? FileManager.default.createDirectory(at: recordingDir, withIntermediateDirectories: true)

        var exported: [URL] = []
        for output in recording.outputs where output.status == .complete {
            if let url = exportOutput(output, to: recordingDir) {
                exported.append(url)
            }
        }

        return exported
    }

    /// Batch export multiple recordings.
    @MainActor
    static func batchExportAll(recordings: [Recording], to directory: URL) -> (exported: Int, failed: Int) {
        var exported = 0
        var failed = 0

        for recording in recordings where recording.status == .complete || recording.status == .completedWithErrors {
            let urls = batchExport(recording: recording, to: directory)
            exported += urls.count
            let expectedCount = recording.outputs.filter { $0.status == .complete }.count
            failed += expectedCount - urls.count
        }

        return (exported, failed)
    }

    /// Copy output content in different formats.
    static func copyAsPlainText(_ content: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
    }

    static func copyAsMarkdown(_ content: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
    }

    static func copyAsHTML(_ markdown: String) {
        let html = markdownToHTML(markdown)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(html, forType: .html)
        // Also set plain text fallback
        NSPasteboard.general.setString(html, forType: .string)
    }

    static func copyAsRichText(_ markdown: String) {
        let html = markdownToHTML(markdown)
        guard let data = html.data(using: .utf8),
              let attributed = try? NSAttributedString(
                data: data,
                options: [.documentType: NSAttributedString.DocumentType.html,
                         .characterEncoding: String.Encoding.utf8.rawValue],
                documentAttributes: nil
              ) else {
            // Fallback to plain text
            copyAsPlainText(markdown)
            return
        }

        let rtfData = try? attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )

        NSPasteboard.general.clearContents()
        if let rtfData {
            NSPasteboard.general.setData(rtfData, forType: .rtf)
        }
        NSPasteboard.general.setString(markdown, forType: .string)
    }

    // MARK: - Helpers

    /// Simple markdown to HTML conversion (basic, no external dependency).
    /// For a production app, use cmark-gfm for full GFM support.
    private static func markdownToHTML(_ markdown: String) -> String {
        var html = markdown

        // Headers
        html = html.replacingOccurrences(of: "(?m)^### (.+)$", with: "<h3>$1</h3>", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?m)^## (.+)$", with: "<h2>$1</h2>", options: .regularExpression)
        html = html.replacingOccurrences(of: "(?m)^# (.+)$", with: "<h1>$1</h1>", options: .regularExpression)

        // Bold and italic
        html = html.replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "<strong>$1</strong>", options: .regularExpression)
        html = html.replacingOccurrences(of: "\\*(.+?)\\*", with: "<em>$1</em>", options: .regularExpression)

        // Line breaks
        html = html.replacingOccurrences(of: "\n\n", with: "</p><p>")
        html = html.replacingOccurrences(of: "\n", with: "<br>")

        return "<html><body style=\"font-family: -apple-system, sans-serif;\"><p>\(html)</p></body></html>"
    }

    private static func buildFileName(output: Output) -> String {
        let templateName = sanitizeFileName(output.template?.name ?? "output")
        let ext = output.template?.format == .markdown ? "md" : "txt"
        return "\(templateName).\(ext)"
    }

    static func sanitizeFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|")
        return name.components(separatedBy: invalid).joined(separator: "-")
    }
}
