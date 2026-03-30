import XCTest
import SwiftData
@testable import PierceNote

final class RecordingTests: XCTestCase {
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
        let recording = Recording(filePath: "/tmp/test.mp3", fileName: "test.mp3")
        XCTAssertEqual(recording.status, .pending)
        XCTAssertNil(recording.error)
        XCTAssertNil(recording.duration)
        XCTAssertNil(recording.fileHash)
        XCTAssertNil(recording.transcript)
        XCTAssertTrue(recording.outputs.isEmpty)
    }

    func testStatusIcon() {
        let recording = Recording(filePath: "/tmp/test.mp3", fileName: "test.mp3")

        recording.status = .pending
        XCTAssertEqual(recording.statusIcon, "clock")

        recording.status = .transcribing
        XCTAssertEqual(recording.statusIcon, "waveform")

        recording.status = .generating
        XCTAssertEqual(recording.statusIcon, "text.badge.star")

        recording.status = .complete
        XCTAssertEqual(recording.statusIcon, "checkmark.circle.fill")

        recording.status = .completedWithErrors
        XCTAssertEqual(recording.statusIcon, "exclamationmark.triangle.fill")

        recording.status = .error
        XCTAssertEqual(recording.statusIcon, "xmark.circle.fill")
    }

    func testPersistence() throws {
        let recording = Recording(filePath: "/tmp/sermon.mp3", fileName: "sermon.mp3", fileHash: "abc123")
        recording.duration = 1800
        context.insert(recording)
        try context.save()

        let descriptor = FetchDescriptor<Recording>()
        let fetched = try context.fetch(descriptor)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.fileName, "sermon.mp3")
        XCTAssertEqual(fetched.first?.fileHash, "abc123")
        XCTAssertEqual(fetched.first?.duration, 1800)
    }

    func testTranscriptRelationship() throws {
        let recording = Recording(filePath: "/tmp/test.mp3", fileName: "test.mp3")
        context.insert(recording)

        let transcript = Transcript(content: "Hello world", engine: "whisperkit", recording: recording)
        context.insert(transcript)
        try context.save()

        XCTAssertNotNil(recording.transcript)
        XCTAssertEqual(recording.transcript?.content, "Hello world")
        XCTAssertEqual(recording.transcript?.engine, "whisperkit")
    }

    func testYouTubeSourceProperties() {
        let recording = Recording(filePath: "", fileName: "Sermon Title")
        recording.sourceType = .youtube
        recording.sourceURL = "https://www.youtube.com/watch?v=abc123"

        XCTAssertEqual(recording.sourceType, .youtube)
        XCTAssertEqual(recording.sourceURL, "https://www.youtube.com/watch?v=abc123")
    }

    func testDefaultSourceTypeIsAudioFile() {
        let recording = Recording(filePath: "/path/to/file.mp3", fileName: "test")
        XCTAssertEqual(recording.sourceType, .audioFile)
        XCTAssertNil(recording.sourceURL)
    }

    func testOutputRelationship() throws {
        let recording = Recording(filePath: "/tmp/test.mp3", fileName: "test.mp3")
        context.insert(recording)

        let template = Template(name: "Summary", prompt: "Summarize: {{transcript}}")
        context.insert(template)

        let output = Output(recording: recording, template: template)
        context.insert(output)
        try context.save()

        XCTAssertEqual(recording.outputs.count, 1)
        XCTAssertEqual(recording.outputs.first?.template?.name, "Summary")
    }
}
