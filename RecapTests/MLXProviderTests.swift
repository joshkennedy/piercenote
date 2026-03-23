import XCTest
@testable import Recap

final class MLXProviderTests: XCTestCase {
    func testBackendName() {
        let provider = MLXProvider()
        XCTAssertEqual(provider.backendName, "mlx")
    }

    func testMemoryCheck() {
        let available = MLXProvider.availableMemory
        // Should return a positive value on any running system
        XCTAssertGreaterThan(available, 0)
    }

    func testDefaultModelChoice() {
        let provider = MLXProvider()
        // Should not crash with default init
        XCTAssertEqual(provider.backendName, "mlx")
    }

    func testGenerateThrowsModelNotLoaded() async {
        let provider = MLXProvider()
        do {
            _ = try await provider.generate(prompt: "test") { _ in }
            XCTFail("Should have thrown")
        } catch let error as LLMError {
            // Should throw either modelNotLoaded or insufficientMemory
            switch error {
            case .modelNotLoaded, .insufficientMemory:
                break // Expected
            default:
                XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }
}
