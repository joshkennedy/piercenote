# YouTube Transcript Import Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Allow users to paste a YouTube URL (video or playlist) and import transcripts directly into PierceNote's LLM generation pipeline, with audio download as a fallback when no captions exist.

**Architecture:** A new `YouTubeImporter` service wraps a bundled `yt-dlp` binary to extract captions and metadata. Recordings created from YouTube imports enter the existing `ProcessingCoordinator` pipeline, skipping transcription when a transcript is already available. The `Recording` model gains `sourceType` and `sourceURL` fields. The `DropZoneView` gets a URL text field.

**Tech Stack:** Swift/SwiftUI, SwiftData, Foundation `Process` (for yt-dlp), bundled `yt-dlp_macos` binary

---

## File Structure

| Action | File | Responsibility |
|--------|------|----------------|
| Create | `PierceNote/Services/YouTubeImporter.swift` | yt-dlp wrapper: URL parsing, caption extraction, metadata fetch, audio fallback |
| Create | `PierceNote/Services/CaptionParser.swift` | VTT/SRT → plaintext conversion |
| Modify | `PierceNote/Models/Recording.swift` | Add `sourceType` enum and `sourceURL` property |
| Modify | `PierceNote/Services/ProcessingCoordinator.swift` | Add `enqueueYouTubeImport(url:)`, skip-transcription logic in `processRecording` |
| Modify | `PierceNote/App/AppState.swift` | Add `importYouTubeURL(url:)` method and YouTube import state |
| Modify | `PierceNote/Views/ContentView.swift` | Add URL text field to `DropZoneView`, YouTube badge in sidebar |
| Create | `PierceNoteTests/CaptionParserTests.swift` | Unit tests for VTT/SRT parsing |
| Create | `PierceNoteTests/YouTubeImporterTests.swift` | Unit tests for URL detection, metadata parsing |
| Modify | `PierceNoteTests/ProcessingCoordinatorTests.swift` | Tests for skip-transcription path |
| Modify | `project.yml` | Add `yt-dlp_macos` to resources (once binary is placed) |

---

### Task 1: CaptionParser — VTT/SRT to Plaintext

**Files:**
- Create: `PierceNote/Services/CaptionParser.swift`
- Create: `PierceNoteTests/CaptionParserTests.swift`

This is a pure function with no dependencies — good starting point.

- [ ] **Step 1: Write failing tests for VTT parsing**

Create `PierceNoteTests/CaptionParserTests.swift`:

```swift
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
        XCTAssertEqual(result, "First line second line of same cue.")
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' -only-testing:PierceNoteTests/CaptionParserTests 2>&1 | tail -20`

Expected: Compile error — `CaptionParser` not defined.

- [ ] **Step 3: Implement CaptionParser**

Create `PierceNote/Services/CaptionParser.swift`:

```swift
import Foundation

/// Parses VTT and SRT caption formats into clean plaintext.
enum CaptionParser {

    /// Auto-detect format and parse to plaintext.
    static func parse(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("WEBVTT") {
            return parseVTT(trimmed)
        }
        // SRT starts with a cue number (digit)
        if let first = trimmed.first, first.isNumber {
            return parseSRT(trimmed)
        }
        return ""
    }

    /// Parse WebVTT format to plaintext.
    static func parseVTT(_ input: String) -> String {
        parseCues(from: input)
    }

    /// Parse SRT format to plaintext.
    static func parseSRT(_ input: String) -> String {
        parseCues(from: input)
    }

    // MARK: - Private

    private static let timestampPattern = #/\d{2}:\d{2}[:\.][\d,.]+ --> \d{2}:\d{2}[:\.][\d,.]+/#
    private static let htmlTagPattern = #/<[^>]+>/#

    private static func parseCues(from input: String) -> String {
        let lines = input.components(separatedBy: .newlines)
        var cueLines: [String] = []
        var inCue = false
        var previousLine: String?

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Skip WEBVTT header, empty lines, cue identifiers, and timestamps
            if trimmed.hasPrefix("WEBVTT") { continue }
            if trimmed.isEmpty {
                inCue = false
                continue
            }
            if trimmed.contains(timestampPattern) {
                inCue = true
                continue
            }
            // Skip numeric cue identifiers (standalone numbers before timestamps)
            if !inCue, trimmed.allSatisfy({ $0.isNumber }) { continue }

            if inCue {
                // Strip HTML tags
                let cleaned = trimmed.replacing(htmlTagPattern, with: "")
                    .trimmingCharacters(in: .whitespaces)
                guard !cleaned.isEmpty else { continue }

                // If this is a continuation line within the same cue, join with space
                if let prev = previousLine, cueLines.last == prev {
                    cueLines[cueLines.count - 1] = prev + " " + cleaned
                } else {
                    // Deduplicate consecutive identical lines
                    if cueLines.last != cleaned {
                        cueLines.append(cleaned)
                    }
                }
                previousLine = cueLines.last
            }
        }

        return cueLines.joined(separator: "\n")
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' -only-testing:PierceNoteTests/CaptionParserTests 2>&1 | tail -20`

Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add PierceNote/Services/CaptionParser.swift PierceNoteTests/CaptionParserTests.swift
git commit -m "feat: add CaptionParser for VTT/SRT to plaintext conversion"
```

---

### Task 2: Recording Model — Add sourceType and sourceURL

**Files:**
- Modify: `PierceNote/Models/Recording.swift`
- Modify: `PierceNoteTests/RecordingTests.swift`

- [ ] **Step 1: Write failing test for new properties**

Add to `PierceNoteTests/RecordingTests.swift`:

```swift
func testYouTubeSourceProperties() {
    let recording = Recording(filePath: "", fileName: "Sermon Title")
    recording.sourceType = .youtube
    recording.sourceURL = "https://www.youtube.com/watch?v=abc123"

    XCTAssertEqual(recording.sourceType, .youtube)
    XCTAssertEqual(recording.sourceURL, "https://www.youtube.com/watch?v=abc123")
}

func testDefaultSourceTypeIsAudioFile() {
    let recording = Recording(filePath: "/path/to/file.mp3", fileName: "test")
    XCTAssertEqual(recording.sourceType, .audioFile)
    XCTAssertNil(recording.sourceURL)
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' -only-testing:PierceNoteTests/RecordingTests 2>&1 | tail -20`

Expected: Compile error — `sourceType` and `sourceURL` not defined.

- [ ] **Step 3: Add sourceType enum and properties to Recording**

In `PierceNote/Models/Recording.swift`, add the enum before the `RecordingStatus` enum (line 4):

```swift
enum RecordingSourceType: String, Codable {
    case audioFile
    case youtube
}
```

Add properties to the `Recording` class after line 23 (`var updatedAt: Date`):

```swift
    // Source tracking
    var sourceType: RecordingSourceType = .audioFile
    var sourceURL: String?
```

Add to the `init` method, after `self.updatedAt = Date()` (line 70):

```swift
        self.sourceType = .audioFile
        self.sourceURL = nil
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' -only-testing:PierceNoteTests/RecordingTests 2>&1 | tail -20`

Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add PierceNote/Models/Recording.swift PierceNoteTests/RecordingTests.swift
git commit -m "feat: add sourceType and sourceURL to Recording model"
```

---

### Task 3: YouTubeImporter Service — URL Detection and Metadata

**Files:**
- Create: `PierceNote/Services/YouTubeImporter.swift`
- Create: `PierceNoteTests/YouTubeImporterTests.swift`

This task builds the service structure and URL validation. The actual yt-dlp execution is in Task 4.

- [ ] **Step 1: Write failing tests for URL detection**

Create `PierceNoteTests/YouTubeImporterTests.swift`:

```swift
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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' -only-testing:PierceNoteTests/YouTubeImporterTests 2>&1 | tail -20`

Expected: Compile error — `YouTubeImporter` not defined.

- [ ] **Step 3: Implement YouTubeImporter with URL parsing and metadata types**

Create `PierceNote/Services/YouTubeImporter.swift`:

```swift
import Foundation

/// Result of importing a single YouTube video.
struct YouTubeImportResult {
    let title: String
    let channelName: String?
    let uploadDate: Date?
    let videoURL: String
    let duration: TimeInterval?
    let transcript: String?   // nil if only audio was available
    let audioURL: URL?        // non-nil only for audio fallback
}

/// Metadata parsed from yt-dlp JSON output.
struct YouTubeVideoMetadata {
    let title: String
    let channelName: String?
    let uploadDate: Date?
    let videoURL: String
    let duration: TimeInterval?
}

/// Errors from YouTube import operations.
enum YouTubeImportError: LocalizedError {
    case invalidURL
    case ytdlpNotFound
    case ytdlpFailed(String)
    case noTranscriptOrAudio
    case videoUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Not a valid YouTube URL."
        case .ytdlpNotFound: "yt-dlp binary not found in app bundle."
        case .ytdlpFailed(let msg): "yt-dlp error: \(msg)"
        case .noTranscriptOrAudio: "No captions or audio available for this video."
        case .videoUnavailable(let msg): "Video unavailable: \(msg)"
        }
    }
}

/// Wraps bundled yt-dlp binary to extract captions and metadata from YouTube.
final class YouTubeImporter: Sendable {

    /// Parsed YouTube URL type.
    enum YouTubeURLType: Equatable {
        case video(String)      // video ID
        case playlist(String)   // playlist ID
    }

    /// Parse a string into a YouTube URL type, or nil if not a valid YouTube URL.
    static func parseURL(_ urlString: String) -> YouTubeURLType? {
        guard let components = URLComponents(string: urlString),
              let host = components.host?.lowercased().replacingOccurrences(of: "www.", with: "")
        else { return nil }

        // Playlist URL: youtube.com/playlist?list=PLxxx
        if host == "youtube.com" {
            // Check for playlist parameter first
            if let listParam = components.queryItems?.first(where: { $0.name == "list" })?.value,
               !listParam.isEmpty {
                return .playlist(listParam)
            }
            // Single video: youtube.com/watch?v=xxx
            if components.path == "/watch",
               let videoID = components.queryItems?.first(where: { $0.name == "v" })?.value,
               !videoID.isEmpty {
                return .video(videoID)
            }
        }

        // Short URL: youtu.be/xxx
        if host == "youtu.be" {
            let videoID = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if !videoID.isEmpty {
                return .video(videoID)
            }
        }

        return nil
    }

    /// Parse yt-dlp JSON metadata output into a YouTubeVideoMetadata.
    static func parseMetadataJSON(_ data: Data) throws -> YouTubeVideoMetadata {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let title = json["title"] as? String,
              let videoURL = json["webpage_url"] as? String
        else {
            throw YouTubeImportError.ytdlpFailed("Failed to parse video metadata JSON")
        }

        let channelName = json["channel"] as? String
        let duration = json["duration"] as? TimeInterval

        var uploadDate: Date?
        if let dateStr = json["upload_date"] as? String {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd"
            uploadDate = formatter.date(from: dateStr)
        }

        return YouTubeVideoMetadata(
            title: title,
            channelName: channelName,
            uploadDate: uploadDate,
            videoURL: videoURL,
            duration: duration
        )
    }

    // MARK: - yt-dlp Execution (implemented in Task 4)

    /// Path to the bundled yt-dlp binary.
    private static var ytdlpURL: URL? {
        Bundle.main.url(forResource: "yt-dlp_macos", withExtension: nil)
    }

    /// Run yt-dlp with arguments and return stdout.
    static func runYTDLP(arguments: [String]) async throws -> Data {
        guard let binaryURL = ytdlpURL else {
            throw YouTubeImportError.ytdlpNotFound
        }

        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = binaryURL
            process.arguments = arguments

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: YouTubeImportError.ytdlpFailed(error.localizedDescription))
                return
            }

            process.waitUntilExit()

            if process.terminationStatus != 0 {
                let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                let errorMsg = String(data: stderrData, encoding: .utf8) ?? "Unknown error"
                continuation.resume(throwing: YouTubeImportError.ytdlpFailed(errorMsg))
                return
            }

            let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            continuation.resume(returning: data)
        }
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' -only-testing:PierceNoteTests/YouTubeImporterTests 2>&1 | tail -20`

Expected: All tests PASS.

- [ ] **Step 5: Commit**

```bash
git add PierceNote/Services/YouTubeImporter.swift PierceNoteTests/YouTubeImporterTests.swift
git commit -m "feat: add YouTubeImporter with URL parsing and metadata extraction"
```

---

### Task 4: YouTubeImporter — Caption Extraction and Audio Fallback

**Files:**
- Modify: `PierceNote/Services/YouTubeImporter.swift`

This task adds the high-level import methods that orchestrate yt-dlp calls for caption extraction and audio download fallback. These methods call `runYTDLP` (which requires the bundled binary), so they can only be fully integration-tested with the binary present. The unit-testable pieces (URL parsing, metadata parsing, caption parsing) are already covered.

- [ ] **Step 1: Add importVideo method to YouTubeImporter**

Add to `YouTubeImporter` class in `PierceNote/Services/YouTubeImporter.swift`, after `runYTDLP`:

```swift
    /// Import a single YouTube video: fetch metadata, extract captions, or download audio as fallback.
    static func importVideo(url: String) async throws -> YouTubeImportResult {
        // Step 1: Fetch metadata as JSON
        let metadataData = try await runYTDLP(arguments: [
            "--dump-json",
            "--no-download",
            url
        ])
        let metadata = try parseMetadataJSON(metadataData)

        // Step 2: Try to get captions
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("piercenote-yt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        // Try manual subtitles first, then auto-generated
        if let transcript = try? await fetchCaptions(url: url, tempDir: tempDir, autoGenerated: false) {
            cleanupTempDir(tempDir)
            return YouTubeImportResult(
                title: metadata.title,
                channelName: metadata.channelName,
                uploadDate: metadata.uploadDate,
                videoURL: metadata.videoURL,
                duration: metadata.duration,
                transcript: transcript,
                audioURL: nil
            )
        }

        if let transcript = try? await fetchCaptions(url: url, tempDir: tempDir, autoGenerated: true) {
            cleanupTempDir(tempDir)
            return YouTubeImportResult(
                title: metadata.title,
                channelName: metadata.channelName,
                uploadDate: metadata.uploadDate,
                videoURL: metadata.videoURL,
                duration: metadata.duration,
                transcript: transcript,
                audioURL: nil
            )
        }

        // Step 3: No captions — download audio as fallback
        let audioURL = tempDir.appendingPathComponent("audio.wav")
        _ = try await runYTDLP(arguments: [
            "--extract-audio",
            "--audio-format", "wav",
            "-o", audioURL.path,
            url
        ])

        guard FileManager.default.fileExists(atPath: audioURL.path) else {
            cleanupTempDir(tempDir)
            throw YouTubeImportError.noTranscriptOrAudio
        }

        return YouTubeImportResult(
            title: metadata.title,
            channelName: metadata.channelName,
            uploadDate: metadata.uploadDate,
            videoURL: metadata.videoURL,
            duration: metadata.duration,
            transcript: nil,
            audioURL: audioURL
        )
    }

    /// Fetch captions from a video using yt-dlp.
    private static func fetchCaptions(url: String, tempDir: URL, autoGenerated: Bool) async throws -> String? {
        let subtitleFlag = autoGenerated ? "--write-auto-sub" : "--write-sub"
        let outputTemplate = tempDir.appendingPathComponent("subs").path

        _ = try await runYTDLP(arguments: [
            subtitleFlag,
            "--sub-lang", "en",
            "--sub-format", "vtt",
            "--skip-download",
            "-o", outputTemplate,
            url
        ])

        // Find the subtitle file yt-dlp created
        let contents = try FileManager.default.contentsOfDirectory(
            at: tempDir,
            includingPropertiesForKeys: nil
        )
        guard let subtitleFile = contents.first(where: { $0.pathExtension == "vtt" || $0.pathExtension == "srt" }),
              let captionText = try? String(contentsOf: subtitleFile, encoding: .utf8)
        else { return nil }

        let parsed = CaptionParser.parse(captionText)
        return parsed.isEmpty ? nil : parsed
    }

    /// Import all videos from a YouTube playlist.
    /// Calls progressCallback with (currentIndex, totalCount, videoTitle) for each video.
    static func importPlaylist(
        url: String,
        progressCallback: @escaping (Int, Int, String) -> Void
    ) async -> (results: [YouTubeImportResult], errors: [(String, Error)]) {
        // Get playlist video URLs
        var videoURLs: [String] = []
        do {
            let data = try await runYTDLP(arguments: [
                "--flat-playlist",
                "--dump-json",
                url
            ])
            // yt-dlp outputs one JSON object per line for flat-playlist
            let lines = String(data: data, encoding: .utf8)?.components(separatedBy: .newlines) ?? []
            for line in lines where !line.isEmpty {
                if let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                   let videoURL = json["url"] as? String {
                    videoURLs.append("https://www.youtube.com/watch?v=\(videoURL)")
                } else if let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                          let videoURL = json["webpage_url"] as? String {
                    videoURLs.append(videoURL)
                }
            }
        } catch {
            return (results: [], errors: [("Playlist", error)])
        }

        var results: [YouTubeImportResult] = []
        var errors: [(String, Error)] = []

        for (index, videoURL) in videoURLs.enumerated() {
            progressCallback(index + 1, videoURLs.count, videoURL)
            do {
                let result = try await importVideo(url: videoURL)
                results.append(result)
            } catch {
                errors.append((videoURL, error))
            }
        }

        return (results: results, errors: errors)
    }

    private static func cleanupTempDir(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
```

- [ ] **Step 2: Run full test suite to verify nothing is broken**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' 2>&1 | tail -20`

Expected: All existing tests PASS.

- [ ] **Step 3: Commit**

```bash
git add PierceNote/Services/YouTubeImporter.swift
git commit -m "feat: add caption extraction and audio fallback to YouTubeImporter"
```

---

### Task 5: ProcessingCoordinator — YouTube Import Entry Point

**Files:**
- Modify: `PierceNote/Services/ProcessingCoordinator.swift`
- Modify: `PierceNoteTests/ProcessingCoordinatorTests.swift`

- [ ] **Step 1: Write failing test for skip-transcription path**

Add to `PierceNoteTests/ProcessingCoordinatorTests.swift`:

```swift
    @MainActor
    func testRecordingWithExistingTranscriptSkipsTranscription() async {
        // Create a template so generation runs
        let template = Template(name: "Summary", prompt: "Summarize: {{transcript}}")
        context.insert(template)
        try? context.save()

        // Create a recording that already has a transcript (simulating YouTube import)
        let recording = Recording(filePath: "", fileName: "YouTube Sermon")
        recording.sourceType = .youtube
        recording.sourceURL = "https://www.youtube.com/watch?v=abc123"
        context.insert(recording)

        let transcript = Transcript(content: "This is the YouTube transcript.", engine: "youtube-captions", recording: recording)
        context.insert(transcript)
        try? context.save()

        // Enqueue via reprocess (which adds to queue)
        coordinator.reprocess(recordingID: recording.id)

        // Wait for processing
        try? await Task.sleep(for: .seconds(2))

        // Verify: transcript content should still be the YouTube one (not re-transcribed)
        let fetched = try? context.fetch(FetchDescriptor<Recording>()).first { $0.id == recording.id }
        XCTAssertEqual(fetched?.transcript?.content, "This is the YouTube transcript.")
        XCTAssertEqual(fetched?.transcript?.engine, "youtube-captions")

        // Verify: mock transcription engine was NOT called (it would change the text)
        // The recording should be complete or completedWithErrors
        XCTAssertTrue(fetched?.status == .complete || fetched?.status == .completedWithErrors)
    }
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' -only-testing:PierceNoteTests/ProcessingCoordinatorTests/testRecordingWithExistingTranscriptSkipsTranscription 2>&1 | tail -20`

Expected: FAIL — the current `processRecording` always runs transcription and will fail because `filePath` is empty.

- [ ] **Step 3: Modify processRecording to skip transcription when transcript exists**

In `PierceNote/Services/ProcessingCoordinator.swift`, replace the `processRecording(id:)` method (lines 145-264) with a version that checks for an existing transcript:

```swift
    private func processRecording(id: UUID) async {
        guard let recording = fetchRecording(id: id) else { return }

        // If no transcript exists, run transcription first
        if recording.transcript == nil {
            guard let engine = transcriptionEngine else {
                markError(recording: recording, message: "No transcription engine configured")
                return
            }

            recording.status = .transcribing
            onStateChange?(id, .transcribing)
            try? modelContext.save()

            do {
                if !engine.isModelLoaded {
                    onProgress?(id, 0, "Downloading transcription model...")
                    try await engine.loadModel()
                }

                onProgress?(id, 0, "Transcribing audio...")
                let result = try await engine.transcribe(fileURL: URL(fileURLWithPath: recording.filePath)) { [weak self] progress, message in
                    Task { @MainActor in
                        self?.onProgress?(id, progress, message)
                    }
                }

                let transcript = Transcript(content: result.text, engine: result.engine, recording: recording)
                modelContext.insert(transcript)
                recording.duration = result.duration
                try? modelContext.save()

                await engine.unloadModel()

            } catch {
                markError(recording: recording, message: "Transcription failed: \(error.localizedDescription)")
                return
            }
        }

        // Step 2: Generate outputs for each enabled template
        guard let llm = llmService else {
            markError(recording: recording, message: "No LLM service configured")
            return
        }

        recording.status = .generating
        onStateChange?(id, .generating)
        onProgress?(id, 0, "Loading AI model...")
        try? modelContext.save()

        let templates = fetchEnabledTemplates()
        guard !templates.isEmpty else {
            recording.status = .complete
            onStateChange?(id, .complete)
            try? modelContext.save()
            return
        }

        var outputs: [Output] = []
        for template in templates {
            let output = Output(recording: recording, template: template)
            modelContext.insert(output)
            outputs.append(output)
        }
        try? modelContext.save()

        guard let transcriptContent = recording.transcript?.content else {
            markError(recording: recording, message: "Transcript missing after transcription")
            return
        }

        snapshotMetadata(recording: recording)

        let settings = AppSettings.shared(in: modelContext)
        let templateContext = buildTemplateContext(recording: recording, settings: settings)

        var hasErrors = false
        for output in outputs {
            guard let template = output.template else { continue }

            output.status = .generating
            onProgress?(id, 0, "Generating \(template.name)...")
            try? modelContext.save()

            var prompt = template.interpolatedPrompt(context: templateContext)
            if let globalInstructions = settings.globalLLMInstructions, !globalInstructions.isEmpty {
                prompt = "IMPORTANT INSTRUCTIONS:\n\(globalInstructions)\n\n\(prompt)"
            }

            do {
                let result = try await llm.generate(prompt: prompt) { [weak self] token in
                    Task { @MainActor in
                        output.content = (output.content ?? "") + token
                        try? self?.modelContext.save()
                    }
                }

                output.content = result.content
                output.status = .complete
                output.llmBackend = result.backend
                output.modelName = result.modelName
                output.generationSeconds = result.durationSeconds
            } catch {
                output.status = .error
                output.error = error.localizedDescription
                hasErrors = true
            }
            try? modelContext.save()
        }

        recording.status = hasErrors ? .completedWithErrors : .complete
        onStateChange?(id, recording.status)
        try? modelContext.save()
    }
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' -only-testing:PierceNoteTests/ProcessingCoordinatorTests 2>&1 | tail -20`

Expected: All tests PASS, including the new skip-transcription test.

- [ ] **Step 5: Commit**

```bash
git add PierceNote/Services/ProcessingCoordinator.swift PierceNoteTests/ProcessingCoordinatorTests.swift
git commit -m "feat: skip transcription in ProcessingCoordinator when transcript already exists"
```

---

### Task 6: ProcessingCoordinator — enqueueYouTubeImport Method

**Files:**
- Modify: `PierceNote/Services/ProcessingCoordinator.swift`

- [ ] **Step 1: Add enqueueYouTubeImport method**

Add to `ProcessingCoordinator` after the `reprocess` method (after line 99):

```swift
    /// Import from a YouTube URL (single video or playlist).
    /// Creates Recordings with transcripts pre-attached (skipping transcription) or with audio for WhisperKit fallback.
    func enqueueYouTubeImport(
        url: String,
        onImportProgress: ((Int, Int, String) -> Void)? = nil
    ) async -> (imported: Int, failed: Int, errors: [String]) {
        guard let urlType = YouTubeImporter.parseURL(url) else {
            return (imported: 0, failed: 0, errors: ["Not a valid YouTube URL."])
        }

        var results: [YouTubeImportResult] = []
        var importErrors: [(String, Error)] = []

        switch urlType {
        case .video:
            do {
                let result = try await YouTubeImporter.importVideo(url: url)
                results.append(result)
            } catch {
                importErrors.append((url, error))
            }

        case .playlist:
            let playlistResult = await YouTubeImporter.importPlaylist(url: url) { current, total, title in
                onImportProgress?(current, total, title)
            }
            results = playlistResult.results
            importErrors = playlistResult.errors
        }

        // Create Recordings from results
        for result in results {
            // Dedup check by sourceURL
            let videoURL = result.videoURL
            let dedup = FetchDescriptor<Recording>(
                predicate: #Predicate { $0.sourceURL == videoURL }
            )
            if let existing = try? modelContext.fetch(dedup), !existing.isEmpty {
                continue // Already imported
            }

            let recording = Recording(
                filePath: result.audioURL?.path ?? "",
                fileName: result.title
            )
            recording.sourceType = .youtube
            recording.sourceURL = result.videoURL
            recording.sermonTitle = result.title
            recording.duration = result.duration
            if let uploadDate = result.uploadDate {
                recording.recordingDate = uploadDate
            }

            // Auto-match speaker from channel name
            if let channelName = result.channelName {
                let speakerDescriptor = FetchDescriptor<Speaker>()
                if let speakers = try? modelContext.fetch(speakerDescriptor),
                   let match = speakers.first(where: {
                       $0.name.localizedCaseInsensitiveCompare(channelName) == .orderedSame
                   }) {
                    recording.speaker = match
                } else {
                    recording.speakerName = channelName
                }
            } else if let primary = Speaker.primary(in: modelContext) {
                recording.speaker = primary
            }

            modelContext.insert(recording)

            // If we have a transcript, attach it directly
            if let transcriptText = result.transcript {
                let transcript = Transcript(
                    content: transcriptText,
                    engine: "youtube-captions",
                    recording: recording
                )
                modelContext.insert(transcript)
            }

            try? modelContext.save()
            queue.append(recording.id)
        }

        processNext()

        let errorMessages = importErrors.map { "\($0.0): \($0.1.localizedDescription)" }
        return (imported: results.count, failed: importErrors.count, errors: errorMessages)
    }
```

- [ ] **Step 2: Run full test suite**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' 2>&1 | tail -20`

Expected: All tests PASS.

- [ ] **Step 3: Commit**

```bash
git add PierceNote/Services/ProcessingCoordinator.swift
git commit -m "feat: add enqueueYouTubeImport to ProcessingCoordinator"
```

---

### Task 7: AppState — YouTube Import Method

**Files:**
- Modify: `PierceNote/App/AppState.swift`

- [ ] **Step 1: Add YouTube import state and method**

Add new state properties to `AppState` after the processing state section (after line 37):

```swift
    // MARK: - YouTube Import

    var isImportingYouTube: Bool = false
    var youtubeImportProgress: String = ""
```

Add the import method after `importFile(url:)` (after line 191):

```swift
    /// Import from a YouTube URL (video or playlist).
    @MainActor
    func importYouTubeURL(_ urlString: String) {
        guard let coordinator else { return }
        isImportingYouTube = true
        youtubeImportProgress = "Starting YouTube import..."

        Task {
            let result = await coordinator.enqueueYouTubeImport(
                url: urlString,
                onImportProgress: { [weak self] current, total, title in
                    Task { @MainActor in
                        self?.youtubeImportProgress = "Importing video \(current) of \(total)..."
                    }
                }
            )

            isImportingYouTube = false
            queueCount = coordinator.queueCount

            if result.failed > 0 {
                let summary = "Imported \(result.imported) video(s). \(result.failed) failed."
                showError(summary)
            }
        }
    }
```

- [ ] **Step 2: Run full test suite**

Run: `xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' 2>&1 | tail -20`

Expected: All tests PASS.

- [ ] **Step 3: Commit**

```bash
git add PierceNote/App/AppState.swift
git commit -m "feat: add importYouTubeURL to AppState"
```

---

### Task 8: DropZoneView — YouTube URL Text Field

**Files:**
- Modify: `PierceNote/Views/ContentView.swift`

- [ ] **Step 1: Add YouTube URL field to DropZoneView**

In `PierceNote/Views/ContentView.swift`, modify `DropZoneView` to add state and the URL field. Add a `@State` property after line 301:

```swift
    @State private var youtubeURL = ""
```

In the `body`, add the YouTube URL section after the "Choose File..." button (after line 322). Insert before the closing `}` of the `VStack`:

```swift
            // YouTube import
            Divider()
                .padding(.horizontal, Theme.spacingXL)
                .padding(.vertical, Theme.spacingXS)

            HStack(spacing: Theme.spacingSM) {
                Image(systemName: "play.rectangle.fill")
                    .foregroundStyle(.red)
                TextField("Paste a YouTube URL...", text: $youtubeURL)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        submitYouTubeURL()
                    }
            }
            .frame(maxWidth: 400)

            if appState.isImportingYouTube {
                HStack(spacing: Theme.spacingSM) {
                    ProgressView()
                        .controlSize(.small)
                    Text(appState.youtubeImportProgress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
```

Add the submit helper method inside `DropZoneView`, after `handleDrop`:

```swift
    private func submitYouTubeURL() {
        let trimmed = youtubeURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard YouTubeImporter.parseURL(trimmed) != nil else {
            youtubeURL = ""
            return
        }
        appState.importYouTubeURL(trimmed)
        youtubeURL = ""
    }
```

- [ ] **Step 2: Build to verify compilation**

Run: `xcodebuild -project PierceNote.xcodeproj -scheme PierceNote -configuration Debug build 2>&1 | tail -10`

Expected: BUILD SUCCEEDED.

- [ ] **Step 3: Commit**

```bash
git add PierceNote/Views/ContentView.swift
git commit -m "feat: add YouTube URL text field to DropZoneView"
```

---

### Task 9: YouTube Badge in Sidebar

**Files:**
- Modify: `PierceNote/Views/ContentView.swift`

- [ ] **Step 1: Find the sidebar recording row and add YouTube badge**

Locate the sidebar recording row in `ContentView.swift`. Find where `recording.displayName` or `recording.statusIcon` is used in the sidebar list. Add a YouTube badge overlay:

After the recording's status icon or next to the title, add:

```swift
if recording.sourceType == .youtube {
    Image(systemName: "play.rectangle.fill")
        .font(.caption2)
        .foregroundStyle(.red)
}
```

- [ ] **Step 2: Add source URL display in RecordingDetailView header**

In the `recordingHeader` section of `RecordingDetailView`, after the recording date display, add:

```swift
if let sourceURL = recording.sourceURL {
    HStack(spacing: Theme.spacingXS) {
        Image(systemName: "play.rectangle.fill")
            .font(.caption)
            .foregroundStyle(.red)
        Link(sourceURL, destination: URL(string: sourceURL)!)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
    }
}
```

- [ ] **Step 3: Build to verify compilation**

Run: `xcodebuild -project PierceNote.xcodeproj -scheme PierceNote -configuration Debug build 2>&1 | tail -10`

Expected: BUILD SUCCEEDED.

- [ ] **Step 4: Commit**

```bash
git add PierceNote/Views/ContentView.swift
git commit -m "feat: add YouTube badge in sidebar and source URL in recording detail"
```

---

### Task 10: Bundle yt-dlp Binary and Update project.yml

**Files:**
- Modify: `project.yml`
- Add: `PierceNote/Resources/yt-dlp_macos` (binary file, downloaded separately)

- [ ] **Step 1: Download yt-dlp standalone macOS binary**

```bash
curl -L https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos -o PierceNote/Resources/yt-dlp_macos
chmod +x PierceNote/Resources/yt-dlp_macos
```

- [ ] **Step 2: Verify binary works**

```bash
PierceNote/Resources/yt-dlp_macos --version
```

Expected: Prints version string (e.g., `2026.03.25`).

- [ ] **Step 3: Ensure Resources directory is included in project.yml**

Check `project.yml` — the `PierceNote` target sources from the `PierceNote` directory, which includes `Resources/`. Verify the binary will be included in the app bundle. If resources need explicit configuration, add:

```yaml
    resources:
      - path: PierceNote/Resources
        buildPhase: resources
```

- [ ] **Step 4: Regenerate Xcode project and build**

```bash
xcodegen generate
xcodebuild -project PierceNote.xcodeproj -scheme PierceNote -configuration Debug build 2>&1 | tail -10
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 5: Commit**

```bash
git add PierceNote/Resources/yt-dlp_macos project.yml
git commit -m "feat: bundle yt-dlp binary for YouTube import"
```

---

### Task 11: Final Integration Test

**Files:**
- All modified files

- [ ] **Step 1: Run full test suite**

```bash
xcodebuild test -project PierceNote.xcodeproj -scheme PierceNoteTests -destination 'platform=macOS' 2>&1 | tail -30
```

Expected: All tests PASS.

- [ ] **Step 2: Build the app**

```bash
xcodebuild -project PierceNote.xcodeproj -scheme PierceNote -configuration Debug build 2>&1 | tail -10
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 3: Manual smoke test**

1. Launch the app
2. Verify the DropZoneView shows the YouTube URL field
3. Paste a YouTube video URL and verify import starts
4. Verify the recording appears in the sidebar with a YouTube badge
5. Verify the transcript is populated and LLM generation runs
6. Verify the recording detail shows the source URL

- [ ] **Step 4: Commit any fixes**

```bash
git add -A
git commit -m "fix: integration fixes for YouTube import"
```
