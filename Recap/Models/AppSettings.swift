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
    case phi4mini
    case llama32

    var displayName: String {
        switch self {
        case .phi4mini: "Phi-4-mini (3.8B, ~2.3GB)"
        case .llama32: "Llama 3.2 3B (~2GB)"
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

    init() {
        self.watchFolderPath = nil
        self.llmBackend = .mlx
        self.mlxModelChoice = .phi4mini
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
