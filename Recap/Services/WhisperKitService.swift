import Foundation
import WhisperKit

/// WhisperKit-based transcription engine for Apple Silicon.
final class WhisperKitService: TranscriptionEngine {
    let engineName = "whisperkit"

    private var whisperKit: WhisperKit?
    private let modelSize: WhisperModelSize

    var isModelLoaded: Bool { whisperKit != nil }

    init(modelSize: WhisperModelSize = .base) {
        self.modelSize = modelSize
    }

    func downloadModel(progress: @escaping TranscriptionProgress) async throws {
        progress(0.0, "Checking WhisperKit model...")
        // WhisperKit handles model download internally during initialization
        progress(1.0, "WhisperKit model ready")
    }

    func loadModel() async throws {
        let config = WhisperKitConfig(
            model: "openai_whisper-\(modelSize.rawValue)",
            computeOptions: .init(audioEncoderCompute: .cpuAndNeuralEngine, textDecoderCompute: .cpuAndNeuralEngine)
        )
        whisperKit = try await WhisperKit(config)
    }

    func unloadModel() async {
        whisperKit = nil
    }

    func transcribe(fileURL: URL, progress: @escaping TranscriptionProgress) async throws -> TranscriptionResult {
        guard let whisperKit else {
            throw TranscriptionError.modelNotLoaded
        }

        progress(0.0, "Starting transcription...")

        let startTime = Date()
        let results = try await whisperKit.transcribe(audioPath: fileURL.path)

        let fullText = results.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)

        guard !fullText.isEmpty else {
            throw TranscriptionError.emptyTranscript
        }

        let duration = Date().timeIntervalSince(startTime)
        progress(1.0, "Transcription complete")

        return TranscriptionResult(text: fullText, duration: duration, engine: engineName)
    }
}

enum TranscriptionError: LocalizedError {
    case modelNotLoaded
    case emptyTranscript
    case unsupportedFormat(String)
    case fileNotFound(String)

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded: "Transcription model is not loaded"
        case .emptyTranscript: "Transcription produced no text"
        case .unsupportedFormat(let ext): "Unsupported audio format: .\(ext)"
        case .fileNotFound(let path): "Audio file not found: \(path)"
        }
    }
}
