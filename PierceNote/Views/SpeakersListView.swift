import SwiftUI
import SwiftData

/// Speaker roster management view — CRUD for church speakers.
struct SpeakersListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Speaker.name) private var speakers: [Speaker]
    @State private var selectedSpeakerID: UUID?
    @State private var isAddingSpeaker = false
    @State private var editingSpeaker: Speaker?

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Speakers")
                    .font(.title2)
                    .fontWeight(.semibold)
                Spacer()
                Button {
                    isAddingSpeaker = true
                } label: {
                    Label("Add Speaker", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.horizontal, Theme.spacingLG)
            .padding(.vertical, Theme.spacingMD)

            Divider()

            if speakers.isEmpty {
                ContentUnavailableView {
                    Label("No Speakers", systemImage: "person.2")
                } description: {
                    Text("Add speakers from your church to personalize generated content.")
                } actions: {
                    Button("Add Speaker") {
                        isAddingSpeaker = true
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                List(selection: $selectedSpeakerID) {
                    ForEach(speakers) { speaker in
                        HStack {
                            SpeakerRowView(speaker: speaker)

                            Button {
                                editingSpeaker = speaker
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("Edit speaker")
                        }
                        .tag(speaker.id)
                        .contextMenu {
                            if !speaker.isPrimary {
                                Button("Set as Primary") {
                                    Speaker.setPrimary(speaker, in: modelContext)
                                }
                            }
                            Button("Edit") {
                                editingSpeaker = speaker
                            }
                            Divider()
                            Button("Delete", role: .destructive) {
                                deleteSpeaker(speaker)
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .sheet(isPresented: $isAddingSpeaker) {
            SpeakerFormView(mode: .add) { name, title, bio, isPrimary in
                let speaker = Speaker(name: name, title: title, bio: bio, isPrimary: false)
                modelContext.insert(speaker)
                if isPrimary {
                    Speaker.setPrimary(speaker, in: modelContext)
                }
                try? modelContext.save()
            }
        }
        .sheet(item: $editingSpeaker) { speaker in
            SpeakerFormView(mode: .edit(speaker)) { name, title, bio, isPrimary in
                speaker.name = name
                speaker.title = title
                speaker.bio = bio
                if isPrimary && !speaker.isPrimary {
                    Speaker.setPrimary(speaker, in: modelContext)
                }
                try? modelContext.save()
            }
        }
        .navigationTitle("Speakers")
    }

    private func deleteSpeaker(_ speaker: Speaker) {
        if selectedSpeakerID == speaker.id {
            selectedSpeakerID = nil
        }
        modelContext.delete(speaker)
        try? modelContext.save()
    }
}

// MARK: - Speaker Row

struct SpeakerRowView: View {
    let speaker: Speaker

    var body: some View {
        HStack(spacing: Theme.spacingSM) {
            Image(systemName: speaker.isPrimary ? "star.circle.fill" : "person.circle")
                .font(.title3)
                .foregroundStyle(speaker.isPrimary ? .yellow : .secondary)

            VStack(alignment: .leading, spacing: Theme.spacingXS) {
                HStack(spacing: Theme.spacingXS) {
                    Text(speaker.name)
                        .font(.body)
                        .fontWeight(speaker.isPrimary ? .semibold : .regular)

                    if speaker.isPrimary {
                        Text("Primary")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, Theme.spacingXS)
                            .padding(.vertical, 2)
                            .background(.quaternary)
                            .clipShape(Capsule())
                    }
                }

                if let title = speaker.title, !title.isEmpty {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text("\(speaker.recordings.count) recording\(speaker.recordings.count == 1 ? "" : "s")")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Spacer()
        }
        .padding(.vertical, Theme.spacingXS)
    }
}

// MARK: - Speaker Form (Add / Edit)

struct SpeakerFormView: View {
    enum Mode: Identifiable {
        case add
        case edit(Speaker)

        var id: String {
            switch self {
            case .add: "add"
            case .edit(let s): s.id.uuidString
            }
        }
    }

    let mode: Mode
    let onSave: (String, String?, String?, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var name: String = ""
    @State private var title: String = ""
    @State private var bio: String = ""
    @State private var isPrimary: Bool = false
    @State private var nameError: String?

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.bordered)
                Spacer()
                Text(isEditing ? "Edit Speaker" : "Add Speaker")
                    .font(.headline)
                Spacer()
                Button(isEditing ? "Save" : "Add") {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()

            Divider()

            Form {
                Section {
                    TextField("Name", text: $name)
                        .textFieldStyle(.roundedBorder)
                    if let error = nameError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    TextField("Title (e.g., Lead Pastor)", text: $title)
                        .textFieldStyle(.roundedBorder)

                    TextField("Bio", text: $bio, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(3...6)
                }

                Section {
                    Toggle("Primary Speaker", isOn: $isPrimary)
                    Text("The primary speaker is auto-assigned to new recordings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 420, height: 380)
        .onAppear {
            if case .edit(let speaker) = mode {
                name = speaker.name
                title = speaker.title ?? ""
                bio = speaker.bio ?? ""
                isPrimary = speaker.isPrimary
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return }

        let excludeID: UUID? = if case .edit(let s) = mode { s.id } else { nil }
        if Speaker.nameExists(trimmedName, excluding: excludeID, in: modelContext) {
            nameError = "A speaker with this name already exists."
            return
        }

        onSave(
            trimmedName,
            title.trimmingCharacters(in: .whitespaces).isEmpty ? nil : title.trimmingCharacters(in: .whitespaces),
            bio.trimmingCharacters(in: .whitespaces).isEmpty ? nil : bio.trimmingCharacters(in: .whitespaces),
            isPrimary
        )
        dismiss()
    }
}
