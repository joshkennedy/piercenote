import Foundation
import SwiftData

enum OutputFormat: String, Codable {
    case markdown
    case plaintext
}

@Model
final class Template {
    var id: UUID
    var name: String
    var prompt: String
    var format: OutputFormat
    var enabled: Bool
    var sortOrder: Int
    var presetSource: String?
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .nullify, inverse: \Output.template)
    var outputs: [Output]

    init(
        name: String,
        prompt: String,
        format: OutputFormat = .markdown,
        enabled: Bool = true,
        sortOrder: Int = 0,
        presetSource: String? = nil
    ) {
        self.id = UUID()
        self.name = name
        self.prompt = prompt
        self.format = format
        self.enabled = enabled
        self.sortOrder = sortOrder
        self.presetSource = presetSource
        self.createdAt = Date()
        self.updatedAt = Date()
        self.outputs = []
    }

    /// Interpolate template variables into the prompt.
    /// If `{{transcript}}` is not present, appends transcript with a header.
    func interpolatedPrompt(transcript: String, filename: String, date: String) -> String {
        var result = prompt
        let hasTranscriptVar = result.contains("{{transcript}}")

        result = result.replacingOccurrences(of: "{{transcript}}", with: transcript)
        result = result.replacingOccurrences(of: "{{filename}}", with: filename)
        result = result.replacingOccurrences(of: "{{date}}", with: date)

        if !hasTranscriptVar {
            result += "\n\nTRANSCRIPT:\n\(transcript)"
        }

        return result
    }
}
