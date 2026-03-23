import XCTest
import SwiftData
@testable import PierceNote

final class AppSettingsTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    @MainActor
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

    func testDefaults() {
        let settings = AppSettings()
        XCTAssertNil(settings.watchFolderPath)
        XCTAssertEqual(settings.llmBackend, .mlx)
        XCTAssertEqual(settings.mlxModelChoice, .graniteMicro)
        XCTAssertEqual(settings.whisperModelSize, .base)
        XCTAssertEqual(settings.activePreset, "church")
        XCTAssertTrue(settings.notificationsEnabled)
        XCTAssertFalse(settings.launchAtLogin)
        XCTAssertNil(settings.exportFolder)
        XCTAssertFalse(settings.onboardingComplete)
    }

    @MainActor
    func testSharedCreatesSingleton() throws {
        let settings1 = AppSettings.shared(in: context)
        try context.save()

        let settings2 = AppSettings.shared(in: context)

        // Should return the same instance, not create a second one
        let descriptor = FetchDescriptor<AppSettings>()
        let all = try context.fetch(descriptor)
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(settings1.llmBackend, settings2.llmBackend)
    }

    func testLLMBackendDisplayNames() {
        XCTAssertEqual(LLMBackend.mlx.displayName, "Local (Built-in)")
        XCTAssertEqual(LLMBackend.ollama.displayName, "Ollama (Local)")
        XCTAssertEqual(LLMBackend.openai.displayName, "OpenAI")
        XCTAssertEqual(LLMBackend.anthropic.displayName, "Anthropic")
    }

    func testMLXModelDisplayNames() {
        XCTAssertEqual(MLXModel.graniteMicro.displayName, "Granite 4.0 Micro 3B (~1.8GB) — Recommended")
        XCTAssertEqual(MLXModel.phi4mini.displayName, "Phi-4-mini (3.8B, ~2.3GB)")
        XCTAssertEqual(MLXModel.llama32.displayName, "Llama 3.2 3B (~2GB)")
    }

    func testWhisperModelSizeDisplayNames() {
        XCTAssertEqual(WhisperModelSize.base.displayName, "Base (~142MB) — Recommended")
        XCTAssertEqual(WhisperModelSize.large.displayName, "Large (~2.9GB)")
    }
}
