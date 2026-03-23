import Foundation
import SwiftData

@Model
final class Transcript {
    var id: UUID
    var recording: Recording?
    var content: String
    var engine: String
    var createdAt: Date
    var updatedAt: Date

    init(
        content: String,
        engine: String,
        recording: Recording? = nil
    ) {
        self.id = UUID()
        self.content = content
        self.engine = engine
        self.recording = recording
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}
