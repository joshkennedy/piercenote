import Foundation
import SwiftData

enum RecordingSourceType: String, Codable {
    case audioFile
    case youtube
}

enum RecordingStatus: String, Codable {
    case pending
    case transcribing
    case generating
    case complete
    case completedWithErrors
    case error
}

@Model
final class Recording {
    var id: UUID
    var filePath: String
    var fileHash: String?
    var fileName: String
    var status: RecordingStatus
    var error: String?
    var duration: TimeInterval?
    var createdAt: Date
    var updatedAt: Date

    // Source tracking (optional for backward compatibility with existing data)
    var sourceType: RecordingSourceType?
    var sourceURL: String?

    // Sermon metadata
    var sermonTitle: String?
    var recordingDate: Date = Date()

    // Speaker relationship (for UI picker — live roster reference)
    var speaker: Speaker?

    // Speaker snapshot fields — frozen at processing time by ProcessingCoordinator.
    // speakerName also serves as the freeform entry field when no roster Speaker is selected.
    // Only ProcessingCoordinator writes to these as snapshots; the speaker picker writes to
    // `speaker` (roster match) or `speakerName` (freeform guest entry).
    var speakerName: String?
    var speakerTitle: String?
    var speakerBio: String?

    // Series relationship (for UI picker)
    var series: Series?

    // Series snapshot fields — frozen at processing time
    var seriesName: String?
    var seriesPosition: Int?

    // Whether outputs are stale due to metadata changes after processing
    var outputsStale: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \Transcript.recording)
    var transcript: Transcript?

    @Relationship(deleteRule: .cascade, inverse: \Output.recording)
    var outputs: [Output]

    init(
        filePath: String,
        fileName: String,
        fileHash: String? = nil,
        status: RecordingStatus = .pending
    ) {
        self.id = UUID()
        self.filePath = filePath
        self.fileHash = fileHash
        self.fileName = fileName
        self.status = status
        self.error = nil
        self.duration = nil
        self.createdAt = Date()
        self.updatedAt = Date()
        self.sourceType = .audioFile
        self.sourceURL = nil
        self.recordingDate = Date()
        self.sermonTitle = nil
        self.speaker = nil
        self.speakerName = nil
        self.speakerTitle = nil
        self.speakerBio = nil
        self.series = nil
        self.seriesName = nil
        self.seriesPosition = nil
        self.outputsStale = false
        self.transcript = nil
        self.outputs = []
    }

    /// Display name: sermon title if set, otherwise file name.
    var displayName: String {
        if let title = sermonTitle, !title.isEmpty {
            return title
        }
        return fileName
    }

    /// Whether the source audio file still exists on disk.
    var sourceFileExists: Bool {
        FileManager.default.fileExists(atPath: filePath)
    }

    /// Status icon for sidebar display.
    var statusIcon: String {
        switch status {
        case .pending: "clock"
        case .transcribing: "waveform"
        case .generating: "text.badge.star"
        case .complete: "checkmark.circle.fill"
        case .completedWithErrors: "exclamationmark.triangle.fill"
        case .error: "xmark.circle.fill"
        }
    }
}
