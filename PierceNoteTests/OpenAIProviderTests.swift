import XCTest
@testable import PierceNote

final class OpenAIProviderTests: XCTestCase {
    func testBackendName() {
        let provider = OpenAIProvider()
        XCTAssertEqual(provider.backendName, "openai")
    }

    func testUnavailableWithoutAPIKey() async {
        // Ensure no key is stored
        KeychainService.delete(forService: "openai")
        let provider = OpenAIProvider()
        let available = await provider.isAvailable
        XCTAssertFalse(available)
    }

    func testThrowsWithoutAPIKey() async {
        KeychainService.delete(forService: "openai")
        let provider = OpenAIProvider()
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
