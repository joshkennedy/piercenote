import XCTest
@testable import PierceNote

final class AnthropicProviderTests: XCTestCase {
    func testBackendName() {
        let provider = AnthropicProvider()
        XCTAssertEqual(provider.backendName, "anthropic")
    }

    func testUnavailableWithoutAPIKey() async {
        KeychainService.delete(forService: "anthropic")
        let provider = AnthropicProvider()
        let available = await provider.isAvailable
        XCTAssertFalse(available)
    }

    func testThrowsWithoutAPIKey() async {
        KeychainService.delete(forService: "anthropic")
        let provider = AnthropicProvider()
        do {
            _ = try await provider.generate(prompt: "test") { _ in }
            XCTFail("Should have thrown")
        } catch let error as LLMError {
            if case .apiKeyMissing = error {
                // Expected
            } else {
                XCTFail("Expected apiKeyMissing, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
