import Foundation

/// Result of importing a single YouTube video.
struct YouTubeImportResult: Sendable {
    let title: String
    let channelName: String?
    let uploadDate: Date?
    let videoURL: String
    let duration: TimeInterval?
    let transcript: String?   // nil if only audio was available
    let audioURL: URL?        // non-nil only for audio fallback
}

/// Metadata parsed from yt-dlp JSON output.
struct YouTubeVideoMetadata: Sendable {
    let title: String
    let channelName: String?
    let uploadDate: Date?
    let videoURL: String
    let duration: TimeInterval?
}

/// Errors from YouTube import operations.
enum YouTubeImportError: LocalizedError, Sendable {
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
    enum YouTubeURLType: Equatable, Sendable {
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

    // MARK: - yt-dlp Execution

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
