import XCTest
@testable import PierceNote

final class OllamaProviderTests: XCTestCase {
    func testBackendName() {
        let provider = OllamaProvider()
        XCTAssertEqual(provider.backendName, "ollama")
    }

    func testUnavailableWhenServerDown() async {
        // Connect to a port that's definitely not running Ollama
        let provider = OllamaProvider(baseURL: URL(string: "http://localhost:19999")!)
        let available = await provider.isAvailable
        XCTAssertFalse(available)
    }
}
