import Foundation
import SwiftData
import CryptoKit
import AppKit

/// Orchestrates the full pipeline: file detection → transcription → LLM generation → output storage.
///
/// Pipeline:
///   ┌──────────┐    ┌─────────────┐    ┌─────────────┐    ┌──────────┐
///   │ Enqueue  │───▶│ Transcribe  │───▶│ Generate    │───▶│ Complete │
///   │ (FIFO)   │    │ (WhisperKit)│    │ (Sequential)│    │ (Store)  │
///   └──────────┘    └─────────────┘    └─────────────┘    └──────────┘
///
/// - FIFO queue, one recording at a time
/// - WhisperKit unloads before MLX loads (sequential model loading)
/// - API backends run one at a time for Ollama, up to 3 concurrent for OpenAI/Anthropic
@MainActor
final class ProcessingCoordinator {
    private let modelContext: ModelContext
    private var transcriptionEngine: TranscriptionEngine?
    private var llmService: LLMService?

    private var queue: [UUID] = []
    private var isProcessing = false
    private var isPaused = false

    /// Callback for UI state updates.
    var onStateChange: ((UUID, RecordingStatus) -> Void)?
    var onProgress: ((UUID, Double, String) -> Void)?

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        setupSleepWakeObservers()
    }

    // MARK: - Configuration

    func setTranscriptionEngine(_ engine: TranscriptionEngine) {
        self.transcriptionEngine = engine
    }

    func setLLMService(_ service: LLMService) {
        self.llmService = service
    }

    // MARK: - Queue Management

    /// Enqueue a new audio file for processing. Performs dedup check.
    func enqueue(fileURL: URL) async {
        // Check file exists
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }

        // Compute file hash for dedup
        let fileHash = computeFileHash(url: fileURL)

        // Check for duplicates (same hash already processed)
        if let hash = fileHash {
            let descriptor = FetchDescriptor<Recording>(
                predicate: #Predicate { $0.fileHash == hash }
            )
            if let existing = try? modelContext.fetch(descriptor), !existing.isEmpty {
                return // Already processed
            }
        }

        // Check for duplicates (same path already in system)
        let path = fileURL.path
        let pathDescriptor = FetchDescriptor<Recording>(
            predicate: #Predicate { $0.filePath == path }
        )
        if let existing = try? modelContext.fetch(pathDescriptor), !existing.isEmpty {
            return // Already tracked
        }

        // Create recording
        let recording = Recording(
            filePath: fileURL.path,
            fileName: fileURL.deletingPathExtension().lastPathComponent,
            fileHash: fileHash
        )
        modelContext.insert(recording)
        try? modelContext.save()

        queue.append(recording.id)
        processNext()
    }

    /// Re-enqueue a recording for reprocessing (e.g., retry after error).
    func reprocess(recordingID: UUID) {
        guard let recording = fetchRecording(id: recordingID) else { return }
        recording.status = .pending
        recording.error = nil
        try? modelContext.save()
        queue.append(recordingID)
        processNext()
    }

    var queueCount: Int { queue.count }

    // MARK: - Crash Recovery

    /// Called on app launch to recover stuck recordings.
    func recoverFromCrash() async -> Int {
        let descriptor = FetchDescriptor<Recording>()
        guard let all = try? modelContext.fetch(descriptor) else { return 0 }
        let stuck = all.filter { $0.status == .transcribing || $0.status == .generating }
        guard !stuck.isEmpty else { return 0 }

        for recording in stuck {
            recording.status = .pending
            recording.error = nil

            // Delete partial outputs from the crashed run
            for output in recording.outputs where output.status == .generating {
                modelContext.delete(output)
            }

            queue.append(recording.id)
        }

        try? modelContext.save()
        processNext()
        return stuck.count
    }

    // MARK: - Processing Pipeline

    private func processNext() {
        guard !isProcessing, !isPaused, !queue.isEmpty else { return }
        guard let recordingID = queue.first else { return }
        queue.removeFirst()

        isProcessing = true

        Task {
            await processRecording(id: recordingID)
            isProcessing = false
            processNext()
        }
    }

    private func processRecording(id: UUID) async {
        guard let recording = fetchRecording(id: id) else { return }

        // Step 1: Transcribe
        guard let engine = transcriptionEngine else {
            markError(recording: recording, message: "No transcription engine configured")
            return
        }

        recording.status = .transcribing
        onStateChange?(id, .transcribing)
        try? modelContext.save()

        do {
            if !engine.isModelLoaded {
                try await engine.loadModel()
            }

            let result = try await engine.transcribe(fileURL: URL(fileURLWithPath: recording.filePath)) { [weak self] progress, message in
                Task { @MainActor in
                    self?.onProgress?(id, progress, message)
                }
            }

            // Store transcript
            let transcript = Transcript(content: result.text, engine: result.engine, recording: recording)
            modelContext.insert(transcript)
            recording.duration = result.duration
            try? modelContext.save()

            // Unload transcription model before LLM
            await engine.unloadModel()

        } catch {
            markError(recording: recording, message: "Transcription failed: \(error.localizedDescription)")
            return
        }

        // Step 2: Generate outputs for each enabled template
        guard let llm = llmService else {
            markError(recording: recording, message: "No LLM service configured")
            return
        }

        recording.status = .generating
        onStateChange?(id, .generating)
        try? modelContext.save()

        let templates = fetchEnabledTemplates()
        guard !templates.isEmpty else {
            recording.status = .complete
            onStateChange?(id, .complete)
            try? modelContext.save()
            return
        }

        // Create output stubs
        var outputs: [Output] = []
        for template in templates {
            let output = Output(recording: recording, template: template)
            modelContext.insert(output)
            outputs.append(output)
        }
        try? modelContext.save()

        guard let transcriptContent = recording.transcript?.content else {
            markError(recording: recording, message: "Transcript missing after transcription")
            return
        }

        // Generate each output sequentially (for local models) or with limited concurrency (API)
        var hasErrors = false
        for output in outputs {
            guard let template = output.template else { continue }

            output.status = .generating
            try? modelContext.save()

            let prompt = template.interpolatedPrompt(
                transcript: transcriptContent,
                filename: recording.fileName,
                date: Self.currentDateString()
            )

            do {
                let result = try await llm.generate(prompt: prompt) { [weak self] token in
                    Task { @MainActor in
                        output.content = (output.content ?? "") + token
                        try? self?.modelContext.save()
                    }
                }

                output.content = result.content
                output.status = .complete
                output.llmBackend = result.backend
                output.modelName = result.modelName
                output.generationSeconds = result.durationSeconds
            } catch {
                output.status = .error
                output.error = error.localizedDescription
                hasErrors = true
            }
            try? modelContext.save()
        }

        // Final status
        recording.status = hasErrors ? .completedWithErrors : .complete
        onStateChange?(id, recording.status)
        try? modelContext.save()
    }

    // MARK: - Sleep/Wake

    private func setupSleepWakeObservers() {
        NotificationCenter.default.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isPaused = true
        }

        NotificationCenter.default.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isPaused = false
            self?.processNext()
        }
    }

    // MARK: - Helpers

    private func fetchRecording(id: UUID) -> Recording? {
        let descriptor = FetchDescriptor<Recording>(
            predicate: #Predicate { $0.id == id }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private func fetchEnabledTemplates() -> [Template] {
        let descriptor = FetchDescriptor<Template>(
            predicate: #Predicate { $0.enabled == true },
            sortBy: [SortDescriptor(\Template.sortOrder)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    private func markError(recording: Recording, message: String) {
        recording.status = .error
        recording.error = message
        onStateChange?(recording.id, .error)
        try? modelContext.save()
    }

    private func computeFileHash(url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func currentDateString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}
