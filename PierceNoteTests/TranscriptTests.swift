import XCTest
import SwiftData
@testable import PierceNote

final class TranscriptTests: XCTestCase {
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
        let transcript = Transcript(content: "Test content", engine: "whisperkit")
        XCTAssertEqual(transcript.content, "Test content")
        XCTAssertEqual(transcript.engine, "whisperkit")
        XCTAssertNil(transcript.recording)
    }

    func testPersistence() throws {
        let transcript = Transcript(content: "Full sermon text here", engine: "parakeet")
        context.insert(transcript)
        try context.save()

        let descriptor = FetchDescriptor<Transcript>()
        let fetched = try context.fetch(descriptor)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.engine, "parakeet")
    }

    func testInverseRelationship() throws {
        let recording = Recording(filePath: "/tmp/test.mp3", fileName: "test.mp3")
        context.insert(recording)

        let transcript = Transcript(content: "Content", engine: "whisperkit", recording: recording)
        context.insert(transcript)
        try context.save()

        XCTAssertEqual(transcript.recording?.id, recording.id)
        XCTAssertEqual(recording.transcript?.id, transcript.id)
    }
}
