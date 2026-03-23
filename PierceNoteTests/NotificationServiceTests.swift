import XCTest
@testable import PierceNote

final class NotificationServiceTests: XCTestCase {
    func testRequestPermissionDoesNotCrash() {
        // Just verifies the method can be called without crashing
        NotificationService.requestPermission()
    }

    func testNotifyCompleteDoesNotCrash() {
        NotificationService.notifyProcessingComplete(fileName: "test-sermon", outputCount: 3)
    }

    func testNotifyErrorDoesNotCrash() {
        NotificationService.notifyProcessingError(fileName: "test-sermon", error: "Test error")
    }
}
