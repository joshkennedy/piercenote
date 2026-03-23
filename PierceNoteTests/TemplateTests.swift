import XCTest
import SwiftData
@testable import PierceNote

final class TemplateTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUp() {
        super.setUp()
        let schema = Schema([Recording.self, Transcript.self, Output.self, Template.self, AppSettings.self, Speaker.self, Series.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try! ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)
    }

    override func tearDown() {
        container = nil
        context = nil
        super.tearDown()
    }

    func testDefaultValues() {
        let template = Template(name: "Test", prompt: "Do something")
        XCTAssertEqual(template.format, .markdown)
        XCTAssertTrue(template.enabled)
        XCTAssertEqual(template.sortOrder, 0)
        XCTAssertNil(template.presetSource)
    }

    func testInterpolationWithTranscriptVariable() {
        let template = Template(
            name: "Summary",
            prompt: "Summarize this: {{transcript}}\nFile: {{filename}}\nDate: {{date}}"
        )

        let context = TemplateContext(
            transcript: "The sermon was about faith.",
            filename: "sermon-2024-03-23",
            date: "2024-03-23",
            churchName: nil,
            website: nil,
            speaker: nil,
            speakerTitle: nil,
            speakerBio: nil,
            seriesName: nil,
            seriesPosition: nil
        )
        let result = template.interpolatedPrompt(context: context)

        XCTAssertTrue(result.contains("The sermon was about faith."))
        XCTAssertTrue(result.contains("sermon-2024-03-23"))
        XCTAssertTrue(result.contains("2024-03-23"))
        XCTAssertFalse(result.contains("{{transcript}}"))
        XCTAssertFalse(result.contains("{{filename}}"))
        XCTAssertFalse(result.contains("{{date}}"))
        // Should NOT auto-append since {{transcript}} was in the prompt
        XCTAssertFalse(result.contains("TRANSCRIPT:"))
    }

    func testInterpolationAutoAppendsTranscript() {
        let template = Template(
            name: "Notes",
            prompt: "Generate sermon notes from the following."
        )

        let context = TemplateContext(
            transcript: "Today we discuss hope.",
            filename: "sermon",
            date: "2024-03-23",
            churchName: nil,
            website: nil,
            speaker: nil,
            speakerTitle: nil,
            speakerBio: nil,
            seriesName: nil,
            seriesPosition: nil
        )
        let result = template.interpolatedPrompt(context: context)

        // Should auto-append transcript since {{transcript}} was NOT in the prompt
        XCTAssertTrue(result.contains("TRANSCRIPT:"))
        XCTAssertTrue(result.contains("Today we discuss hope."))
    }

    func testInterpolationWithAllVariables() {
        let template = Template(
            name: "Full",
            prompt: "Speaker: {{speaker}}, {{speaker_title}}\nBio: {{speaker_bio}}\nChurch: {{church_name}}\nWeb: {{website}}\nSeries: {{series_name}} Part {{series_position}}\n{{transcript}}"
        )

        let context = TemplateContext(
            transcript: "Test transcript.",
            filename: "test",
            date: "2024-03-23",
            churchName: "Grace Church",
            website: "grace.org",
            speaker: "Pastor Mike",
            speakerTitle: "Lead Pastor",
            speakerBio: "20 years of ministry.",
            seriesName: "Faith Series",
            seriesPosition: 3
        )
        let result = template.interpolatedPrompt(context: context)

        XCTAssertTrue(result.contains("Pastor Mike"))
        XCTAssertTrue(result.contains("Lead Pastor"))
        XCTAssertTrue(result.contains("20 years of ministry."))
        XCTAssertTrue(result.contains("Grace Church"))
        XCTAssertTrue(result.contains("grace.org"))
        XCTAssertTrue(result.contains("Faith Series"))
        XCTAssertTrue(result.contains("Part 3"))
    }

    func testInterpolationNilsUsePlaceholders() {
        let template = Template(
            name: "Placeholders",
            prompt: "Speaker: {{speaker}}\nChurch: {{church_name}}"
        )

        let context = TemplateContext(
            transcript: "Test.",
            filename: "test",
            date: "2024-03-23",
            churchName: nil,
            website: nil,
            speaker: nil,
            speakerTitle: nil,
            speakerBio: nil,
            seriesName: nil,
            seriesPosition: nil
        )
        let result = template.interpolatedPrompt(context: context)

        XCTAssertTrue(result.contains("[Speaker]"))
        XCTAssertTrue(result.contains("[Church Name]"))
    }

    func testPersistence() throws {
        let template = Template(
            name: "Sermon Notes",
            prompt: "Create notes from {{transcript}}",
            format: .markdown,
            sortOrder: 1,
            presetSource: "church"
        )
        context.insert(template)
        try context.save()

        let descriptor = FetchDescriptor<Template>()
        let fetched = try context.fetch(descriptor)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.name, "Sermon Notes")
        XCTAssertEqual(fetched.first?.presetSource, "church")
    }
}
