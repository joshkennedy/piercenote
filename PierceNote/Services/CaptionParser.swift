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
        var allLines: [String] = []  // All unique output lines in order
        var currentCueLines: [String] = []  // Lines in the current cue
        var inCue = false

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("WEBVTT") { continue }
            if trimmed.isEmpty {
                if inCue {
                    // End of cue — process collected lines
                    processCue(currentCueLines, into: &allLines)
                    currentCueLines = []
                }
                inCue = false
                continue
            }
            if trimmed.contains(timestampPattern) {
                // If we were already in a cue (no blank line between cues), flush it
                if inCue && !currentCueLines.isEmpty {
                    processCue(currentCueLines, into: &allLines)
                    currentCueLines = []
                }
                inCue = true
                continue
            }
            if !inCue, trimmed.allSatisfy({ $0.isNumber }) { continue }

            if inCue {
                let cleaned = trimmed.replacing(htmlTagPattern, with: "")
                    .trimmingCharacters(in: .whitespaces)
                if !cleaned.isEmpty {
                    currentCueLines.append(cleaned)
                }
            }
        }

        // Flush any remaining cue
        if !currentCueLines.isEmpty {
            processCue(currentCueLines, into: &allLines)
        }

        return allLines.joined(separator: "\n")
    }

    /// Add lines from a cue that aren't already present at the end of allLines.
    /// Handles rolling windows where the first N lines of a new cue repeat the last N lines.
    private static func processCue(_ cueLines: [String], into allLines: inout [String]) {
        guard !cueLines.isEmpty else { return }

        if allLines.isEmpty {
            allLines.append(contentsOf: cueLines)
            return
        }

        // Find how many leading lines of this cue match trailing lines of allLines
        var overlapCount = 0
        for candidateOverlap in 1...min(cueLines.count, allLines.count) {
            let tailSlice = allLines.suffix(candidateOverlap)
            let headSlice = cueLines.prefix(candidateOverlap)
            if Array(tailSlice) == Array(headSlice) {
                overlapCount = candidateOverlap
            }
        }

        // Append only the non-overlapping lines
        let newLines = cueLines.dropFirst(overlapCount)
        allLines.append(contentsOf: newLines)
    }
}
