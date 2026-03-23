import Foundation
import SwiftData

enum LLMBackend: String, Codable, CaseIterable {
    case mlx
    case ollama
    case openai
    case anthropic

    var displayName: String {
        switch self {
        case .mlx: "Local (Built-in)"
        case .ollama: "Ollama (Local)"
        case .openai: "OpenAI"
        case .anthropic: "Anthropic"
        }
    }
}

enum MLXModel: String, Codable, CaseIterable {
    case graniteMicro
    case graniteTiny
    case phi4mini
    case llama32

    var displayName: String {
        switch self {
        case .graniteMicro: "Granite 4.0 Micro 3B (~1.8GB) — Recommended"
        case .graniteTiny: "Granite 4.0 Tiny 7B (~4GB)"
        case .phi4mini: "Phi-4-mini (3.8B, ~2.3GB)"
        case .llama32: "Llama 3.2 3B (~2GB)"
        }
    }

    /// HuggingFace model ID for MLX-format 4-bit quantized model.
    var huggingFaceID: String {
        switch self {
        case .graniteMicro: "mlx-community/granite-3.3-2b-instruct-4bit"
        case .graniteTiny: "mlx-community/granite-4.0-h-tiny-3bit-MLX"
        case .phi4mini: "mlx-community/Phi-4-mini-instruct-4bit"
        case .llama32: "mlx-community/Llama-3.2-3B-Instruct-4bit"
        }
    }
}

enum WhisperModelSize: String, Codable, CaseIterable {
    case tiny, base, small, medium, large

    var displayName: String {
        switch self {
        case .tiny: "Tiny (~39MB)"
        case .base: "Base (~142MB) — Recommended"
        case .small: "Small (~466MB)"
        case .medium: "Medium (~1.5GB)"
        case .large: "Large (~2.9GB)"
        }
    }
}

/// Singleton settings model. Fetch with `FetchDescriptor<AppSettings>()` and use first result,
/// or create a default instance if none exists.
@Model
final class AppSettings {
    var watchFolderPath: String?
    var llmBackend: LLMBackend
    var mlxModelChoice: MLXModel
    var whisperModelSize: WhisperModelSize
    var activePreset: String
    var notificationsEnabled: Bool
    var launchAtLogin: Bool
    var exportFolder: String?
    var onboardingComplete: Bool

    // Church / organization context
    var organizationName: String?
    var organizationWebsite: String?

    // Global LLM instructions applied to every prompt
    var globalLLMInstructions: String?

    init() {
        self.watchFolderPath = nil
        self.llmBackend = .mlx
        self.mlxModelChoice = .graniteMicro
        self.whisperModelSize = .base
        self.activePreset = "church"
        self.notificationsEnabled = true
        self.launchAtLogin = false
        self.exportFolder = nil
        self.onboardingComplete = false
    }

    /// Fetch or create the singleton settings instance.
    @MainActor
    static func shared(in context: ModelContext) -> AppSettings {
        let descriptor = FetchDescriptor<AppSettings>()
        if let existing = try? context.fetch(descriptor).first {
            return existing
        }
        let settings = AppSettings()
        context.insert(settings)
        return settings
    }
}
