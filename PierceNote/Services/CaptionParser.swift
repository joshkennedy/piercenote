import Foundation

/// Parses VTT and SRT caption formats into clean plaintext.
enum CaptionParser {

    /// Auto-detect format and parse to plaintext.
    static func parse(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("WEBVTT") {
            return parseVTT(trimmed)
        }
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

    nonisolated(unsafe) private static let timestampPattern = #/\d{2}:\d{2}[:\.][\d,.]+ --> \d{2}:\d{2}[:\.][\d,.]+/#
    nonisolated(unsafe) private static let htmlTagPattern = #/<[^>]+>/#

    private static func parseCues(from input: String) -> String {
        let lines = input.components(separatedBy: .newlines)
        var cueLines: [String] = []
        var inCue = false
        var previousLine: String?

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("WEBVTT") { continue }
            if trimmed.isEmpty {
                inCue = false
                previousLine = nil
                continue
            }
            if trimmed.contains(timestampPattern) {
                inCue = true
                continue
            }
            if !inCue, trimmed.allSatisfy({ $0.isNumber }) { continue }

            if inCue {
                let cleaned = trimmed.replacing(htmlTagPattern, with: "")
                    .trimmingCharacters(in: .whitespaces)
                guard !cleaned.isEmpty else { continue }

                if let prev = previousLine, cueLines.last == prev {
                    cueLines[cueLines.count - 1] = prev + " " + cleaned
                } else {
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
