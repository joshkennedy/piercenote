import XCTest
@testable import PierceNote

final class YouTubeImporterTests: XCTestCase {

    // MARK: - URL Detection

    func testDetectsSingleVideoURL() {
        let result = YouTubeImporter.parseURL("https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        XCTAssertEqual(result, .video("dQw4w9WgXcQ"))
    }

    func testDetectsShortVideoURL() {
        let result = YouTubeImporter.parseURL("https://youtu.be/dQw4w9WgXcQ")
        XCTAssertEqual(result, .video("dQw4w9WgXcQ"))
    }

    func testDetectsPlaylistURL() {
        let result = YouTubeImporter.parseURL("https://www.youtube.com/playlist?list=PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf")
        XCTAssertEqual(result, .playlist("PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf"))
    }

    func testDetectsVideoInPlaylistURL() {
        let result = YouTubeImporter.parseURL("https://www.youtube.com/watch?v=abc123&list=PLxyz789")
        XCTAssertEqual(result, .playlist("PLxyz789"))
    }

    func testRejectsNonYouTubeURL() {
        let result = YouTubeImporter.parseURL("https://vimeo.com/123456")
        XCTAssertNil(result)
    }

    func testRejectsGarbage() {
        let result = YouTubeImporter.parseURL("not a url at all")
        XCTAssertNil(result)
    }

    func testRejectsEmptyString() {
        let result = YouTubeImporter.parseURL("")
        XCTAssertNil(result)
    }

    // MARK: - Metadata JSON Parsing

    func testParsesVideoMetadata() {
        let json: [String: Any] = [
            "title": "Sunday Sermon - Faith",
            "channel": "Grace Church",
            "upload_date": "20260315",
            "webpage_url": "https://www.youtube.com/watch?v=abc123",
            "duration": 3600.0
        ]
        let jsonData = try! JSONSerialization.data(withJSONObject: json)
        let result = try! YouTubeImporter.parseMetadataJSON(jsonData)

        XCTAssertEqual(result.title, "Sunday Sermon - Faith")
        XCTAssertEqual(result.channelName, "Grace Church")
        XCTAssertEqual(result.videoURL, "https://www.youtube.com/watch?v=abc123")
        XCTAssertEqual(result.duration, 3600.0)
        XCTAssertNotNil(result.uploadDate)
    }

    func testParsesMetadataWithMissingOptionalFields() {
        let json: [String: Any] = [
            "title": "Untitled",
            "webpage_url": "https://www.youtube.com/watch?v=abc123"
        ]
        let jsonData = try! JSONSerialization.data(withJSONObject: json)
        let result = try! YouTubeImporter.parseMetadataJSON(jsonData)

        XCTAssertEqual(result.title, "Untitled")
        XCTAssertNil(result.channelName)
        XCTAssertNil(result.uploadDate)
        XCTAssertNil(result.duration)
    }
}
