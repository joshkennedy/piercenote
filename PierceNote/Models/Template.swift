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
    func interpolatedPrompt(context: TemplateContext) -> String {
        var result = prompt
        let hasTranscriptVar = result.contains("{{transcript}}")

        result = result.replacingOccurrences(of: "{{transcript}}", with: context.transcript)
        result = result.replacingOccurrences(of: "{{filename}}", with: context.filename)
        result = result.replacingOccurrences(of: "{{date}}", with: context.date)
        result = result.replacingOccurrences(of: "{{church_name}}", with: context.churchName ?? "[Church Name]")
        result = result.replacingOccurrences(of: "{{organization}}", with: context.churchName ?? "[Organization]")
        result = result.replacingOccurrences(of: "{{website}}", with: context.website ?? "")
        result = result.replacingOccurrences(of: "{{speaker}}", with: context.speaker ?? "[Speaker]")
        result = result.replacingOccurrences(of: "{{speaker_title}}", with: context.speakerTitle ?? "")
        result = result.replacingOccurrences(of: "{{speaker_bio}}", with: context.speakerBio ?? "")
        result = result.replacingOccurrences(of: "{{series_name}}", with: context.seriesName ?? "")
        result = result.replacingOccurrences(of: "{{series_position}}", with: context.seriesPosition.map(String.init) ?? "")

        if !hasTranscriptVar {
            result += "\n\nTRANSCRIPT:\n\(context.transcript)"
        }

        return result
    }
}

/// All template interpolation variables bundled into a single struct.
struct TemplateContext {
    let transcript: String
    let filename: String
    let date: String
    let churchName: String?
    let website: String?
    let speaker: String?
    let speakerTitle: String?
    let speakerBio: String?
    let seriesName: String?
    let seriesPosition: Int?

    /// All available template variables and their categories for the template editor UI.
    static let availableVariables: [(category: String, variables: [(name: String, token: String)])] = [
        ("Content", [
            ("Transcript", "{{transcript}}"),
            ("Filename", "{{filename}}"),
            ("Date", "{{date}}"),
        ]),
        ("Speaker", [
            ("Speaker", "{{speaker}}"),
            ("Speaker Title", "{{speaker_title}}"),
            ("Speaker Bio", "{{speaker_bio}}"),
        ]),
        ("Church", [
            ("Church Name", "{{church_name}}"),
            ("Website", "{{website}}"),
        ]),
        ("Series", [
            ("Series Name", "{{series_name}}"),
            ("Series Position", "{{series_position}}"),
        ]),
    ]
}
