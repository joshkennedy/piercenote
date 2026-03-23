import Foundation
import SwiftData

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
        self.transcript = nil
        self.outputs = []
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
