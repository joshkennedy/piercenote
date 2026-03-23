import XCTest
@testable import PierceNote

final class WhisperKitServiceTests: XCTestCase {
    func testEngineName() {
        let service = WhisperKitService()
        XCTAssertEqual(service.engineName, "whisperkit")
    }

    func testNotLoadedByDefault() {
        let service = WhisperKitService()
        XCTAssertFalse(service.isModelLoaded)
    }

    func testTranscriptionErrorDescriptions() {
        XCTAssertNotNil(TranscriptionError.modelNotLoaded.errorDescription)
        XCTAssertNotNil(TranscriptionError.emptyTranscript.errorDescription)
        XCTAssertNotNil(TranscriptionError.unsupportedFormat("xyz").errorDescription)
        XCTAssertNotNil(TranscriptionError.fileNotFound("/tmp/missing").errorDescription)

        XCTAssertTrue(TranscriptionError.unsupportedFormat("xyz").errorDescription!.contains("xyz"))
    }
}
