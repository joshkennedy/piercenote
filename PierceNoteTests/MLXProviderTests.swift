import XCTest
@testable import PierceNote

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

    func testIsNotLoadedByDefault() {
        let provider = MLXProvider()
        XCTAssertFalse(provider.isModelLoaded)
    }
}
