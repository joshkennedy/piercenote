import Foundation
import SwiftData

@Model
final class Series {
    var id: UUID
    var name: String
    var seriesDescription: String?
    var createdAt: Date

    @Relationship(deleteRule: .nullify, inverse: \Recording.series)
    var recordings: [Recording]

    init(
        name: String,
        seriesDescription: String? = nil
    ) {
        self.id = UUID()
        self.name = name
        self.seriesDescription = seriesDescription
        self.createdAt = Date()
        self.recordings = []
    }
}
