import XCTest
import SwiftData
@testable import PierceNote

final class OutputTests: XCTestCase {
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
        let output = Output()
        XCTAssertEqual(output.status, .pending)
        XCTAssertNil(output.content)
        XCTAssertNil(output.error)
        XCTAssertNil(output.llmBackend)
        XCTAssertNil(output.modelName)
        XCTAssertNil(output.generationSeconds)
        XCTAssertNil(output.exportedPath)
    }

    func testMetadataTracking() throws {
        let output = Output()
        output.status = .complete
        output.content = "Summary of sermon"
        output.llmBackend = "mlx"
        output.modelName = "phi-4-mini"
        output.generationSeconds = 12.5
        context.insert(output)
        try context.save()

        let descriptor = FetchDescriptor<Output>()
        let fetched = try context.fetch(descriptor)
        XCTAssertEqual(fetched.first?.llmBackend, "mlx")
        XCTAssertEqual(fetched.first?.modelName, "phi-4-mini")
        XCTAssertEqual(fetched.first?.generationSeconds, 12.5)
    }

    func testRelationships() throws {
        let recording = Recording(filePath: "/tmp/test.mp3", fileName: "test.mp3")
        let template = Template(name: "Notes", prompt: "Generate notes")
        context.insert(recording)
        context.insert(template)

        let output = Output(recording: recording, template: template)
        context.insert(output)
        try context.save()

        XCTAssertEqual(output.recording?.id, recording.id)
        XCTAssertEqual(output.template?.name, "Notes")
    }
}
