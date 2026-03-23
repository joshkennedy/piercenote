import XCTest
@testable import PierceNote

final class AudioFileTypesTests: XCTestCase {
    func testSupportedExtensions() {
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.mp3")))
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.wav")))
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.m4a")))
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.flac")))
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.aac")))
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.aiff")))
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.ogg")))
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.webm")))
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.wma")))
    }

    func testUnsupportedExtensions() {
        XCTAssertFalse(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.txt")))
        XCTAssertFalse(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.pdf")))
        XCTAssertFalse(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.mov")))
        XCTAssertFalse(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.jpg")))
    }

    func testCaseInsensitive() {
        // pathExtension returns lowercased, but let's verify the set is lowercase
        XCTAssertTrue(AudioFileTypes.isSupported(url: URL(fileURLWithPath: "/tmp/test.MP3")))
    }

    func testContentTypesNotEmpty() {
        XCTAssertFalse(AudioFileTypes.supportedContentTypes.isEmpty)
    }
}
