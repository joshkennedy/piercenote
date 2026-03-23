import Foundation

/// Callback for streaming token output.
typealias LLMStreamCallback = (String) -> Void

/// Result of a completed LLM generation.
struct LLMGenerationResult {
    let content: String
    let backend: String
    let modelName: String
    let durationSeconds: Double
}

/// Protocol for LLM backends (MLX, Ollama, OpenAI, Anthropic).
protocol LLMService {
    var backendName: String { get }
    var isAvailable: Bool { get async }

    /// Generate text from a prompt, streaming tokens via callback.
    func generate(prompt: String, stream: @escaping LLMStreamCallback) async throws -> LLMGenerationResult
}

/// Errors specific to LLM generation.
enum LLMError: LocalizedError {
    case modelNotLoaded
    case apiKeyMissing
    case connectionFailed(String)
    case rateLimited
    case emptyResponse
    case modelRefusal
    case invalidResponse(String)
    case insufficientMemory(available: UInt64, required: UInt64)

    var errorDescription: String? {
        switch self {
        case .modelNotLoaded: "LLM model is not loaded"
        case .apiKeyMissing: "API key is missing — configure it in Settings"
        case .connectionFailed(let detail): "Connection failed: \(detail)"
        case .rateLimited: "Rate limited — retrying automatically"
        case .emptyResponse: "Model returned an empty response"
        case .modelRefusal: "Model declined to generate content"
        case .invalidResponse(let detail): "Invalid response: \(detail)"
        case .insufficientMemory(let avail, let req):
            "Insufficient memory: \(avail / 1_000_000_000)GB available, \(req / 1_000_000_000)GB required"
        }
    }
}
