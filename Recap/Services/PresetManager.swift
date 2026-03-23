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
        case "podcast": return podcastPreset()
        case "meeting": return meetingPreset()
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

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 5,
                presetSource: "church"
            ),
        ]
    }

    // MARK: - Podcast Preset

    private static func podcastPreset() -> [Template] {
        [
            Template(
                name: "Show Notes",
                prompt: """
                Create detailed show notes for this podcast episode. Include:
                - Episode title suggestion
                - One-line summary
                - Key topics discussed (with approximate timestamps if detectable from context)
                - Guest information (if mentioned)
                - Resources, links, or references mentioned
                - Key quotes or soundbites

                Format in Markdown with clear headers.

                File: {{filename}}

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 0,
                presetSource: "podcast"
            ),
            Template(
                name: "Episode Summary",
                prompt: """
                Write a compelling 2-3 paragraph episode summary for podcast directories (Apple Podcasts, Spotify). Hook the reader in the first sentence. Mention key topics and any guests. End with why someone should listen. Under 250 words.

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .plaintext,
                sortOrder: 1,
                presetSource: "podcast"
            ),
            Template(
                name: "YouTube Description",
                prompt: """
                Write a YouTube description for this podcast episode video. Include:
                - Attention-grabbing first line
                - Episode summary (2-3 sentences)
                - Timestamps for key topics (estimate from context)
                - Links section placeholder
                - 8-10 relevant hashtags
                - Subscribe CTA

                Optimize for YouTube search.

                File: {{filename}}
                Date: {{date}}

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .plaintext,
                sortOrder: 2,
                presetSource: "podcast"
            ),
            Template(
                name: "Social Media Posts",
                prompt: """
                Create a set of social media posts to promote this podcast episode:

                ## Twitter/X Thread (3-5 tweets)
                - First tweet: hook + episode link placeholder
                - Middle tweets: key insights or quotes
                - Final tweet: CTA to listen

                ## Instagram Caption
                One caption with emojis, line breaks for readability, and 10-15 relevant hashtags at the end.

                ## LinkedIn Post
                Professional tone, 2-3 paragraphs, focused on insights and takeaways. No hashtags.

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 3,
                presetSource: "podcast"
            ),
            Template(
                name: "Blog Post",
                prompt: """
                Transform this podcast episode into a blog post. Include:
                - SEO-friendly title
                - Introduction that hooks the reader
                - Main content organized by topic (use the conversation flow as a guide)
                - Key quotes from the discussion
                - Conclusion with takeaways
                - CTA to listen to the full episode

                Write in a conversational but polished tone. 800-1200 words. Format in Markdown.

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 4,
                presetSource: "podcast"
            ),
        ]
    }

    // MARK: - Meeting Preset

    private static func meetingPreset() -> [Template] {
        [
            Template(
                name: "Action Items",
                prompt: """
                Extract all action items from this meeting transcript. For each action item, include:
                - **What:** Clear description of the task
                - **Who:** Person responsible (if mentioned)
                - **When:** Deadline or timeframe (if mentioned)
                - **Context:** Brief note on why this was decided

                Format as a numbered list in Markdown. If ownership or deadlines aren't clear, note "TBD."

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 0,
                presetSource: "meeting"
            ),
            Template(
                name: "Meeting Summary",
                prompt: """
                Write a concise meeting summary email. Include:
                - **Subject line** suggestion
                - **Attendees** (list names mentioned)
                - **Key Decisions** (numbered list)
                - **Discussion Highlights** (2-3 paragraphs covering main topics)
                - **Action Items** (brief list with owners)
                - **Next Steps** (what happens next, next meeting date if mentioned)

                Professional but not stuffy tone. Suitable for sending to all attendees.

                Meeting date: {{date}}

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 1,
                presetSource: "meeting"
            ),
            Template(
                name: "Key Decisions",
                prompt: """
                Extract all decisions made during this meeting. For each decision:
                - State the decision clearly
                - Note the context or problem it addresses
                - Note any dissenting opinions or alternatives discussed
                - Note who made or approved the decision (if clear)

                Format as a numbered list. Only include actual decisions, not discussion points or open questions.

                TRANSCRIPT:
                {{transcript}}
                """,
                format: .markdown,
                sortOrder: 2,
                presetSource: "meeting"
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
    static let availablePresets = ["church", "podcast", "meeting"]

    /// Human-readable descriptions for presets.
    static func presetDescription(_ preset: String) -> String {
        switch preset {
        case "church": return "Sermon notes, bulletin summary, small group guide, YouTube & podcast descriptions"
        case "podcast": return "Show notes, episode summary, social posts, blog post, YouTube description"
        case "meeting": return "Action items, meeting summary email, key decisions log"
        default: return ""
        }
    }

    /// Template count for a preset.
    static func templateCount(for preset: String) -> Int {
        presetTemplates(for: preset)?.count ?? 0
    }
}
