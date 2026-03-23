import Foundation
import SwiftData

enum OutputStatus: String, Codable {
    case pending
    case generating
    case complete
    case error
}

@Model
final class Output {
    var id: UUID
    var recording: Recording?
    var template: Template?
    var content: String?
    var status: OutputStatus
    var error: String?
    var exportedPath: String?
    var llmBackend: String?
    var modelName: String?
    var generationSeconds: Double?
    var createdAt: Date
    var updatedAt: Date

    init(
        recording: Recording? = nil,
        template: Template? = nil,
        status: OutputStatus = .pending
    ) {
        self.id = UUID()
        self.recording = recording
        self.template = template
        self.content = nil
        self.status = status
        self.error = nil
        self.exportedPath = nil
        self.llmBackend = nil
        self.modelName = nil
        self.generationSeconds = nil
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}
