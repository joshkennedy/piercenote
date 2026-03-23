import Foundation
import SwiftData

/// Manages preset template packs and import/export.
enum PresetManager {

    // MARK: - Preset Pack Loading

    /// Install a preset pack, replacing any existing templates from the same source.
    @MainActor
    static func installPreset(_ preset: String, in context: ModelContext) {
        guard let templates = presetTemplates(for: preset) else { return }

        // Remove existing templates from this preset source
        let descriptor = FetchDescriptor<Template>(
            predicate: #Predicate { $0.presetSource == preset }
        )
        if let existing = try? context.fetch(descriptor) {
            for template in existing {
                context.delete(template)
            }
        }

        // Insert new templates
        for template in templates {
            context.insert(template)
        }
        try? context.save()
    }

    /// Get the template definitions for a given preset.
    static func presetTemplates(for preset: String) -> [Template]? {
        switch preset {
        case "church": return churchPreset()
        default: return nil
        }
    }

    // MARK: - Church Preset

    private static func churchPreset() -> [Template] {
        [
            Template(
                name: "Sermon Notes",
                prompt: """
                You are a church communications assistant. Given the following sermon transcript, create structured sermon notes including:
                - Sermon title and speaker (if mentioned)
                - Key scripture references (with full chapter:verse citations)
                - 3-5 main points with brief explanations
                - Notable quotes from the sermon
                - A closing reflection or prayer point

                Format the output in clean Markdown with headers and bullet points.

                Speaker: {{speaker}}, {{speaker_title}}

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 0,
                presetSource: "church"
            ),
            Template(
                name: "Bulletin Summary",
                prompt: """
                Write a concise 1-paragraph summary of this sermon suitable for a church bulletin or weekly newsletter. Include the main theme, key scripture, and one takeaway. Keep it under 150 words. Warm, inviting tone.

                Speaker: {{speaker}}
                Church: {{church_name}}

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .plaintext,
                sortOrder: 1,
                presetSource: "church"
            ),
            Template(
                name: "Extended Summary",
                prompt: """
                Write a 2-3 paragraph summary of this sermon for the church website. Include:
                - The main theme and scripture passages
                - Key points and illustrations used
                - Practical applications mentioned

                Write in third person. Warm but informative tone. Suitable for someone who missed the service.

                Speaker: {{speaker}}, {{speaker_title}}
                Church: {{church_name}}

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 2,
                presetSource: "church"
            ),
            Template(
                name: "YouTube Description",
                prompt: """
                Write a YouTube video description for this sermon recording. Include:
                - An engaging opening line (not clickbait)
                - 2-3 sentence summary of the sermon
                - Key scripture references with timestamps if available
                - Relevant hashtags (5-8, church/faith related)
                - A call to action to subscribe and visit the church website

                Optimize for YouTube SEO. Include the sermon title prominently.

                Speaker: {{speaker}}
                Bio: {{speaker_bio}}
                Church: {{church_name}}
                Website: {{website}}
                Series: {{series_name}} (Part {{series_position}})
                File: {{filename}}
                Date: {{date}}

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .plaintext,
                sortOrder: 3,
                presetSource: "church"
            ),
            Template(
                name: "Podcast Description",
                prompt: """
                Write a podcast episode description for this sermon. Include:
                - Episode title suggestion
                - 2-3 sentence hook that makes someone want to listen
                - Key topics covered (as bullet points)
                - Scripture references mentioned
                - Brief speaker bio prompt: "[Speaker name] is..."

                Keep it conversational and inviting. Under 200 words.

                Speaker: {{speaker}}
                Bio: {{speaker_bio}}
                Church: {{church_name}}

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .plaintext,
                sortOrder: 4,
                presetSource: "church"
            ),
            Template(
                name: "Small Group Guide",
                prompt: """
                Create a small group discussion guide based on this sermon for a Wednesday night group or Bible study. Include:

                ## Recap
                A brief 2-3 paragraph summary of the sermon's main points, weaving in the key themes naturally.

                ## Discussion Questions
                5-7 discussion questions that:
                - Start with an icebreaker related to the topic
                - Progress from observation ("What did the pastor say about...") to interpretation ("Why do you think...") to application ("How can we...")
                - Include at least one question about the scripture passages
                - End with a practical application question for the coming week

                ## Prayer Points
                3-4 suggested prayer points based on the sermon themes.

                Format in clean Markdown. The questions should feel conversational, not academic.

                Speaker: {{speaker}}
                Series: {{series_name}} (Part {{series_position}})

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 5,
                presetSource: "church"
            ),
        ]
    }

    // MARK: - Import/Export

    struct ExportablePreset: Codable {
        let name: String
        let version: Int
        let templates: [ExportableTemplate]
    }

    struct ExportableTemplate: Codable {
        let name: String
        let prompt: String
        let format: String
        let sortOrder: Int
    }

    /// Export a preset pack to JSON data.
    @MainActor
    static func exportPreset(_ presetSource: String, from context: ModelContext) -> Data? {
        let descriptor = FetchDescriptor<Template>(
            predicate: #Predicate { $0.presetSource == presetSource },
            sortBy: [SortDescriptor(\Template.sortOrder)]
        )
        guard let templates = try? context.fetch(descriptor), !templates.isEmpty else { return nil }

        let exportable = ExportablePreset(
            name: presetSource,
            version: 1,
            templates: templates.map { t in
                ExportableTemplate(
                    name: t.name,
                    prompt: t.prompt,
                    format: t.format.rawValue,
                    sortOrder: t.sortOrder
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(exportable)
    }

    /// Import a preset pack from JSON data.
    @MainActor
    static func importPreset(from data: Data, in context: ModelContext) -> String? {
        let decoder = JSONDecoder()
        guard let preset = try? decoder.decode(ExportablePreset.self, from: data) else {
            return nil
        }

        // Remove existing templates from this source
        let source = preset.name
        let descriptor = FetchDescriptor<Template>(
            predicate: #Predicate { $0.presetSource == source }
        )
        if let existing = try? context.fetch(descriptor) {
            for template in existing {
                context.delete(template)
            }
        }

        // Insert imported templates
        for t in preset.templates {
            let format = OutputFormat(rawValue: t.format) ?? .markdown
            let template = Template(
                name: t.name,
                prompt: t.prompt,
                format: format,
                sortOrder: t.sortOrder,
                presetSource: preset.name
            )
            context.insert(template)
        }

        try? context.save()
        return preset.name
    }

    /// Available preset names for the UI.
    static let availablePresets = ["church"]

    /// Human-readable descriptions for presets.
    static func presetDescription(_ preset: String) -> String {
        switch preset {
        case "church": return "Sermon notes, bulletin summary, small group guide, YouTube & podcast descriptions"
        default: return ""
        }
    }

    /// Template count for a preset.
    static func templateCount(for preset: String) -> Int {
        presetTemplates(for: preset)?.count ?? 0
    }
}
