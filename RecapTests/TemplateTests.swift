import XCTest
import SwiftData
@testable import Recap

final class TemplateTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUp() {
        super.setUp()
        let schema = Schema([Recording.self, Transcript.self, Output.self, Template.self, AppSettings.self])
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

        let result = template.interpolatedPrompt(
            transcript: "The sermon was about faith.",
            filename: "sermon-2024-03-23",
            date: "2024-03-23"
        )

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

        let result = template.interpolatedPrompt(
            transcript: "Today we discuss hope.",
            filename: "sermon",
            date: "2024-03-23"
        )

        // Should auto-append transcript since {{transcript}} was NOT in the prompt
        XCTAssertTrue(result.contains("TRANSCRIPT:"))
        XCTAssertTrue(result.contains("Today we discuss hope."))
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
