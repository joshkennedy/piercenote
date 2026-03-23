import Foundation
import MLXLMCommon
import MLXLLM

/// MLX Swift local LLM backend for Apple Silicon.
/// Downloads and runs quantized models from HuggingFace via mlx-swift-lm.
final class MLXProvider: LLMService {
    let backendName = "mlx"

    private let modelChoice: MLXModel
    private var modelContainer: ModelContainer?

    /// Minimum available memory (bytes) required to load the model.
    private static let minimumMemoryBytes: UInt64 = 4_000_000_000 // 4GB

    init(modelChoice: MLXModel = .graniteMicro) {
        self.modelChoice = modelChoice
    }

    var isAvailable: Bool {
        get async {
            Self.availableMemory >= Self.minimumMemoryBytes
        }
    }

    /// Whether a model is currently loaded and ready for generation.
    var isModelLoaded: Bool { modelContainer != nil }

    /// Download and load the model. Reports progress via callback (0.0–1.0).
    func loadModel(progress: @escaping @Sendable (Double) -> Void) async throws {
        let available = Self.availableMemory
        guard available >= Self.minimumMemoryBytes else {
            throw LLMError.insufficientMemory(available: available, required: Self.minimumMemoryBytes)
        }

        let configuration = ModelConfiguration(id: modelChoice.huggingFaceID)
        modelContainer = try await LLMModelFactory.shared.loadContainer(
            configuration: configuration
        ) { prog in
            progress(prog.fractionCompleted)
        }
    }

    /// Unload the model and free memory.
    func unloadModel() {
        modelContainer = nil
    }

    func generate(prompt: String, stream: @escaping LLMStreamCallback) async throws -> LLMGenerationResult {
        let available = Self.availableMemory
        guard available >= Self.minimumMemoryBytes else {
            throw LLMError.insufficientMemory(available: available, required: Self.minimumMemoryBytes)
        }

        // Load model on demand if not already loaded
        if modelContainer == nil {
            try await loadModel { _ in }
        }

        guard let container = modelContainer else {
            throw LLMError.modelNotLoaded
        }

        let startTime = Date()
        var fullContent = ""

        let userInput = UserInput(prompt: prompt)
        let lmInput = try await container.prepare(input: userInput)
        let params = GenerateParameters(temperature: 0.7)

        let tokenStream = try await container.generate(input: lmInput, parameters: params)

        for await generation in tokenStream {
            switch generation {
            case .chunk(let text):
                fullContent += text
                stream(text)
            case .info:
                break
            default:
                break
            }
        }

        guard !fullContent.isEmpty else {
            throw LLMError.emptyResponse
        }

        let duration = Date().timeIntervalSince(startTime)
        return LLMGenerationResult(
            content: fullContent,
            backend: backendName,
            modelName: modelChoice.huggingFaceID,
            durationSeconds: duration
        )
    }

    // MARK: - Memory Check

    /// Available physical memory in bytes.
    static var availableMemory: UInt64 {
        var pageSize: vm_size_t = 0
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)

        host_page_size(mach_host_self(), &pageSize)

        let result = withUnsafeMutablePointer(to: &vmStats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        guard result == KERN_SUCCESS else { return 0 }
        return UInt64(vmStats.free_count + vmStats.inactive_count) * UInt64(pageSize)
    }
}
