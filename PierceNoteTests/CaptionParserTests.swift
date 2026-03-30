import XCTest
@testable import PierceNote

final class CaptionParserTests: XCTestCase {

    // MARK: - VTT Parsing

    func testParsesBasicVTT() {
        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:04.000
        Hello and welcome to today's sermon.

        00:00:04.500 --> 00:00:08.000
        We're going to talk about faith.
        """
        let result = CaptionParser.parseVTT(vtt)
        XCTAssertEqual(result, "Hello and welcome to today's sermon.\nWe're going to talk about faith.")
    }

    func testVTTStripsHTMLTags() {
        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:04.000
        <b>Bold</b> and <i>italic</i> text.
        """
        let result = CaptionParser.parseVTT(vtt)
        XCTAssertEqual(result, "Bold and italic text.")
    }

    func testVTTHandlesMultilineCues() {
        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:04.000
        First line
        second line of same cue.
        """
        let result = CaptionParser.parseVTT(vtt)
        XCTAssertEqual(result, "First line\nsecond line of same cue.")
    }

    func testVTTHandlesRollingWindowCaptions() {
        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:03.000
        Hello and welcome

        00:00:02.000 --> 00:00:04.000
        Hello and welcome
        to today's sermon

        00:00:03.000 --> 00:00:05.000
        to today's sermon
        Let us begin
        """
        let result = CaptionParser.parseVTT(vtt)
        XCTAssertEqual(result, "Hello and welcome\nto today's sermon\nLet us begin")
    }

    func testVTTDeduplicatesRepeatedLines() {
        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:03.000
        Hello and welcome.

        00:00:03.000 --> 00:00:05.000
        Hello and welcome.

        00:00:05.000 --> 00:00:07.000
        Let us begin.
        """
        let result = CaptionParser.parseVTT(vtt)
        XCTAssertEqual(result, "Hello and welcome.\nLet us begin.")
    }

    func testVTTIgnoresCueIdentifiers() {
        let vtt = """
        WEBVTT

        1
        00:00:01.000 --> 00:00:04.000
        First cue.

        2
        00:00:04.500 --> 00:00:08.000
        Second cue.
        """
        let result = CaptionParser.parseVTT(vtt)
        XCTAssertEqual(result, "First cue.\nSecond cue.")
    }

    // MARK: - SRT Parsing

    func testParsesBasicSRT() {
        let srt = """
        1
        00:00:01,000 --> 00:00:04,000
        Hello and welcome.

        2
        00:00:04,500 --> 00:00:08,000
        Let us begin.
        """
        let result = CaptionParser.parseSRT(srt)
        XCTAssertEqual(result, "Hello and welcome.\nLet us begin.")
    }

    // MARK: - Auto-detection

    func testAutoDetectsVTT() {
        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:04.000
        Hello.
        """
        let result = CaptionParser.parse(vtt)
        XCTAssertEqual(result, "Hello.")
    }

    func testAutoDetectsSRT() {
        let srt = """
        1
        00:00:01,000 --> 00:00:04,000
        Hello.
        """
        let result = CaptionParser.parse(srt)
        XCTAssertEqual(result, "Hello.")
    }

    func testEmptyInputReturnsEmptyString() {
        XCTAssertEqual(CaptionParser.parse(""), "")
    }
}
