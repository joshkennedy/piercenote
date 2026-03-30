import XCTest
import SwiftData
@testable import PierceNote

// MARK: - Mock Transcription Engine

final class MockTranscriptionEngine: TranscriptionEngine {
    let engineName = "mock"
    var isModelLoaded = false
    var shouldFail = false
    var transcriptText = "This is a test transcript about faith and hope."

    func downloadModel(progress: @escaping TranscriptionProgress) async throws {
        progress(1.0, "Done")
    }

    func loadModel() async throws {
        isModelLoaded = true
    }

    func unloadModel() async {
        isModelLoaded = false
    }

    func transcribe(fileURL: URL, progress: @escaping TranscriptionProgress) async throws -> TranscriptionResult {
        if shouldFail { throw TranscriptionError.emptyTranscript }
        progress(0.5, "Transcribing...")
        progress(1.0, "Done")
        return TranscriptionResult(text: transcriptText, duration: 5.0, engine: engineName)
    }
}

// MARK: - Mock LLM Service

final class MockLLMService: LLMService {
    let backendName = "mock"
    var isAvailable: Bool { get async { true } }
    var shouldFail = false
    var generatedContent = "Generated summary content."

    func generate(prompt: String, stream: @escaping LLMStreamCallback) async throws -> LLMGenerationResult {
        if shouldFail { throw LLMError.emptyResponse }
        stream(generatedContent)
        return LLMGenerationResult(
            content: generatedContent,
            backend: backendName,
            modelName: "mock-model",
            durationSeconds: 1.0
        )
    }
}

// MARK: - Tests

final class ProcessingCoordinatorTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!
    private var coordinator: ProcessingCoordinator!
    private var mockEngine: MockTranscriptionEngine!
    private var mockLLM: MockLLMService!

    @MainActor
    override func setUp() {
        super.setUp()
        let schema = Schema([Recording.self, Transcript.self, Output.self, Template.self, AppSettings.self, Speaker.self, Series.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try! ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)

        coordinator = ProcessingCoordinator(modelContext: context)
        mockEngine = MockTranscriptionEngine()
        mockLLM = MockLLMService()
        coordinator.setTranscriptionEngine(mockEngine)
        coordinator.setLLMService(mockLLM)
    }

    override func tearDown() {
        coordinator = nil
        container = nil
        context = nil
        super.tearDown()
    }

    @MainActor
    func testCrashRecovery() async throws {
        // Create recordings in "stuck" states
        let transcribing = Recording(filePath: "/tmp/stuck1.mp3", fileName: "stuck1")
        transcribing.status = .transcribing
        context.insert(transcribing)

        let generating = Recording(filePath: "/tmp/stuck2.mp3", fileName: "stuck2")
        generating.status = .generating
        context.insert(generating)

        // Create a partial output for the generating recording
        let partialOutput = Output(recording: generating, status: .generating)
        context.insert(partialOutput)
        try context.save()

        let recovered = await coordinator.recoverFromCrash()
        XCTAssertEqual(recovered, 2)

        // Both should be reset to pending
        XCTAssertEqual(transcribing.status, .pending)
        XCTAssertEqual(generating.status, .pending)
    }

    @MainActor
    func testDuplicateDetectionByHash() async throws {
        // Create a temp file
        let tempFile = FileManager.default.temporaryDirectory.appendingPathComponent("test-\(UUID()).mp3")
        try Data(repeating: 0xAB, count: 256).write(to: tempFile)
        defer { try? FileManager.default.removeItem(at: tempFile) }

        // Enqueue once
        await coordinator.enqueue(fileURL: tempFile)

        let descriptor = FetchDescriptor<Recording>()
        let recordings = try context.fetch(descriptor)
        XCTAssertEqual(recordings.count, 1)

        // Enqueue again — should be skipped (same hash)
        await coordinator.enqueue(fileURL: tempFile)
        let recordingsAfter = try context.fetch(descriptor)
        XCTAssertEqual(recordingsAfter.count, 1)
    }

    @MainActor
    func testDuplicateDetectionByPath() async throws {
        // Manually create a recording for a path
        let recording = Recording(filePath: "/tmp/existing.mp3", fileName: "existing")
        context.insert(recording)
        try context.save()

        // Create a file at that path
        FileManager.default.createFile(atPath: "/tmp/existing.mp3", contents: Data(repeating: 0, count: 64))
        defer { try? FileManager.default.removeItem(atPath: "/tmp/existing.mp3") }

        await coordinator.enqueue(fileURL: URL(fileURLWithPath: "/tmp/existing.mp3"))

        let descriptor = FetchDescriptor<Recording>()
        let recordings = try context.fetch(descriptor)
        XCTAssertEqual(recordings.count, 1) // Should not create a duplicate
    }

    @MainActor
    func testRecordingWithExistingTranscriptSkipsTranscription() async {
        // Create a template so generation runs
        let template = Template(name: "Summary", prompt: "Summarize: {{transcript}}")
        context.insert(template)
        try? context.save()

        // Create a recording that already has a transcript (simulating YouTube import)
        let recording = Recording(filePath: "", fileName: "YouTube Sermon")
        recording.sourceType = .youtube
        recording.sourceURL = "https://www.youtube.com/watch?v=abc123"
        context.insert(recording)

        let transcript = Transcript(content: "This is the YouTube transcript.", engine: "youtube-captions", recording: recording)
        context.insert(transcript)
        try? context.save()

        // Enqueue via reprocess (which adds to queue)
        coordinator.reprocess(recordingID: recording.id)

        // Wait for processing
        try? await Task.sleep(for: .seconds(2))

        // Verify: transcript content should still be the YouTube one (not re-transcribed)
        let fetched = try? context.fetch(FetchDescriptor<Recording>()).first { $0.id == recording.id }
        XCTAssertEqual(fetched?.transcript?.content, "This is the YouTube transcript.")
        XCTAssertEqual(fetched?.transcript?.engine, "youtube-captions")

        // Verify: the recording should be complete or completedWithErrors
        XCTAssertTrue(fetched?.status == .complete || fetched?.status == .completedWithErrors)
    }

    @MainActor
    func testCurrentDateString() {
        let dateStr = ProcessingCoordinator.currentDateString()
        // Should be in YYYY-MM-DD format
        let parts = dateStr.split(separator: "-")
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts[0].count, 4)
        XCTAssertEqual(parts[1].count, 2)
        XCTAssertEqual(parts[2].count, 2)
    }
}
