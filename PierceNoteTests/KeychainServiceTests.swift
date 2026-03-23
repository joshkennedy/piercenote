import XCTest
@testable import PierceNote

final class KeychainServiceTests: XCTestCase {
    private let testService = "test-service-\(UUID().uuidString)"

    override func tearDown() {
        KeychainService.delete(forService: testService)
        super.tearDown()
    }

    func testSaveAndRetrieve() {
        let saved = KeychainService.save(key: "sk-test-12345", forService: testService)
        XCTAssertTrue(saved)

        let retrieved = KeychainService.get(forService: testService)
        XCTAssertEqual(retrieved, "sk-test-12345")
    }

    func testUpdate() {
        KeychainService.save(key: "old-key", forService: testService)
        KeychainService.save(key: "new-key", forService: testService)

        let retrieved = KeychainService.get(forService: testService)
        XCTAssertEqual(retrieved, "new-key")
    }

    func testDelete() {
        KeychainService.save(key: "to-delete", forService: testService)
        let deleted = KeychainService.delete(forService: testService)
        XCTAssertTrue(deleted)

        let retrieved = KeychainService.get(forService: testService)
        XCTAssertNil(retrieved)
    }

    func testGetNonexistent() {
        let retrieved = KeychainService.get(forService: "nonexistent-service-\(UUID().uuidString)")
        XCTAssertNil(retrieved)
    }
}
