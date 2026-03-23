import Foundation

/// Progress callback: (fractionComplete: 0.0–1.0, statusMessage: String)
typealias TranscriptionProgress = (Double, String) -> Void

/// Result of a successful transcription.
struct TranscriptionResult {
    let text: String
    let duration: TimeInterval
    let engine: String
}

/// Protocol for transcription backends (WhisperKit, Parakeet).
protocol TranscriptionEngine {
    var engineName: String { get }
    var isModelLoaded: Bool { get }

    /// Download the model if not already present. Reports progress.
    func downloadModel(progress: @escaping TranscriptionProgress) async throws

    /// Load the model into memory.
    func loadModel() async throws

    /// Unload the model from memory to free resources.
    func unloadModel() async

    /// Transcribe an audio file at the given path.
    func transcribe(fileURL: URL, progress: @escaping TranscriptionProgress) async throws -> TranscriptionResult
}
