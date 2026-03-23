import Foundation
import SwiftData

@Model
final class Speaker {
    var id: UUID
    var name: String
    var title: String?
    var bio: String?
    var isPrimary: Bool
    var createdAt: Date

    @Relationship(deleteRule: .nullify, inverse: \Recording.speaker)
    var recordings: [Recording]

    init(
        name: String,
        title: String? = nil,
        bio: String? = nil,
        isPrimary: Bool = false
    ) {
        self.id = UUID()
        self.name = name
        self.title = title
        self.bio = bio
        self.isPrimary = isPrimary
        self.createdAt = Date()
        self.recordings = []
    }

    /// Set this speaker as the primary, unsetting all others in the context.
    @MainActor
    static func setPrimary(_ speaker: Speaker, in context: ModelContext) {
        let descriptor = FetchDescriptor<Speaker>(
            predicate: #Predicate { $0.isPrimary == true }
        )
        if let others = try? context.fetch(descriptor) {
            for other in others {
                other.isPrimary = false
            }
        }
        speaker.isPrimary = true
        try? context.save()
    }

    /// Fetch the current primary speaker.
    @MainActor
    static func primary(in context: ModelContext) -> Speaker? {
        let descriptor = FetchDescriptor<Speaker>(
            predicate: #Predicate { $0.isPrimary == true }
        )
        return try? context.fetch(descriptor).first
    }

    /// Validate name uniqueness (case-insensitive) before insert.
    @MainActor
    static func nameExists(_ name: String, excluding: UUID? = nil, in context: ModelContext) -> Bool {
        let lowered = name.lowercased()
        let descriptor = FetchDescriptor<Speaker>()
        guard let all = try? context.fetch(descriptor) else { return false }
        return all.contains { $0.name.lowercased() == lowered && $0.id != excluding }
    }
}
