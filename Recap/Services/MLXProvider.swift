import Foundation

/// MLX Swift local LLM backend (Phi-4-mini or Llama 3.2 3B on Apple Silicon).
///
/// NOTE: Full MLX Swift integration requires the mlx-swift-examples package.
/// This implementation provides the interface and memory checks.
/// The actual model loading and generation will be connected when the MLX Swift
/// package is added (requires specific repo structure).
final class MLXProvider: LLMService {
    let backendName = "mlx"

    private let modelChoice: MLXModel
    private var isLoaded = false

    /// Minimum available memory (bytes) required to load the model.
    private static let minimumMemoryBytes: UInt64 = 4_000_000_000 // 4GB

    init(modelChoice: MLXModel = .phi4mini) {
        self.modelChoice = modelChoice
    }

    var isAvailable: Bool {
        get async {
            Self.availableMemory >= Self.minimumMemoryBytes
        }
    }

    func generate(prompt: String, stream: @escaping LLMStreamCallback) async throws -> LLMGenerationResult {
        // Check memory before loading
        let available = Self.availableMemory
        guard available >= Self.minimumMemoryBytes else {
            throw LLMError.insufficientMemory(available: available, required: Self.minimumMemoryBytes)
        }

        // TODO: Connect MLX Swift model loading and generation
        // For now, throw an error indicating the model needs to be downloaded/configured
        throw LLMError.modelNotLoaded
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
