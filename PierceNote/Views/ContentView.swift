import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var appState = appState

        NavigationSplitView(
            columnVisibility: Binding(
                get: { appState.isSidebarVisible ? .all : .detailOnly },
                set: { appState.isSidebarVisible = ($0 != .detailOnly) }
            )
        ) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: Theme.sidebarWidth, ideal: Theme.sidebarWidth)
        } detail: {
            WorkspaceView()
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                if appState.isProcessing {
                    HStack(spacing: Theme.spacingSM) {
                        ProgressView()
                            .controlSize(.small)
                        if let name = appState.currentRecordingName {
                            Text(name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    appState.isInspectorVisible.toggle()
                } label: {
                    Image(systemName: "sidebar.right")
                }
                .help("Toggle Inspector (⌘I)")
            }
        }
        .inspector(isPresented: $appState.isInspectorVisible) {
            InspectorView()
                .inspectorColumnWidth(min: Theme.inspectorWidth, ideal: Theme.inspectorWidth, max: 400)
        }
        .alert("Error", isPresented: $appState.showAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            if let msg = appState.alertMessage {
                Text(msg)
            }
        }
        .onAppear {
            appState.setup(modelContext: modelContext)
            // Check if onboarding is needed
            let settings = AppSettings.shared(in: modelContext)
            if !settings.onboardingComplete {
                appState.showOnboarding = true
            }
        }
        .sheet(isPresented: $appState.showOnboarding) {
            OnboardingView()
                .environment(appState)
                .modelContainer(for: [Recording.self, Transcript.self, Output.self, Template.self, AppSettings.self, Speaker.self, Series.self])
        }
    }
}

// MARK: - Sidebar

struct SidebarView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Recording.createdAt, order: .reverse) private var recordings: [Recording]
    @State private var searchText = ""

    var filteredRecordings: [Recording] {
        if searchText.isEmpty { return recordings }
        return recordings.filter { $0.fileName.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedRecordingID) {
            Section("Recordings") {
                ForEach(filteredRecordings) { recording in
                    RecordingRow(recording: recording)
                        .tag(recording.id)
                        .contextMenu {
                            recordingContextMenu(for: recording)
                        }
                }
            }
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Search recordings")
        .listStyle(.sidebar)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers: providers)
            return true
        }
        .onChange(of: appState.selectedRecordingID) { _, newValue in
            if newValue != nil {
                appState.selectedSection = .recordings
            }
        }

        Divider()

        List(selection: $appState.selectedSection) {
            Label("Templates", systemImage: "doc.text")
                .tag(AppState.SidebarSection.templates)
            Label("Speakers", systemImage: "person.2")
                .tag(AppState.SidebarSection.speakers)
            Label("Settings", systemImage: "gear")
                .tag(AppState.SidebarSection.settings)
        }
        .listStyle(.sidebar)
        .frame(maxHeight: 100)
        .onChange(of: appState.selectedSection) { _, newValue in
            if newValue != .recordings {
                appState.selectedRecordingID = nil
            }
        }

        // Status bar
        VStack(spacing: Theme.spacingXS) {
            if appState.isProcessing {
                HStack(spacing: Theme.spacingXS) {
                    ProgressView()
                        .controlSize(.mini)
                    Text(appState.processingStage.isEmpty ? "Processing..." : appState.processingStage)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, Theme.spacingSM)
            }

            if appState.isWatching {
                HStack(spacing: Theme.spacingXS) {
                    Circle()
                        .fill(.green)
                        .frame(width: 6, height: 6)
                    Text("Watching")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, Theme.spacingSM)
            }
        }
        .padding(.bottom, Theme.spacingXS)
    }

    @ViewBuilder
    private func recordingContextMenu(for recording: Recording) -> some View {
        if recording.status == .error {
            Button("Retry Processing") {
                appState.coordinator?.reprocess(recordingID: recording.id)
            }
        }

        if recording.status == .complete || recording.status == .completedWithErrors {
            Button("Reprocess") {
                appState.coordinator?.reprocess(recordingID: recording.id)
            }
        }

        if let transcript = recording.transcript {
            Button("Copy Transcript") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(transcript.content, forType: .string)
            }
        }

        Divider()

        if recording.sourceFileExists {
            Button("Reveal in Finder") {
                NSWorkspace.shared.selectFile(recording.filePath, inFileViewerRootedAtPath: "")
            }
        }

        Divider()

        Button("Delete", role: .destructive) {
            if appState.selectedRecordingID == recording.id {
                appState.selectedRecordingID = nil
            }
            modelContext.delete(recording)
            try? modelContext.save()
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                guard let data = data as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                guard AudioFileTypes.isSupported(url: url) else { return }
                Task { @MainActor in
                    appState.importFile(url: url)
                }
            }
        }
    }
}

// MARK: - Recording Row

struct RecordingRow: View {
    let recording: Recording

    var body: some View {
        HStack(spacing: Theme.spacingSM) {
            statusIndicator

            VStack(alignment: .leading, spacing: Theme.spacingXS) {
                HStack(spacing: Theme.spacingXS) {
                    Text(recording.displayName)
                        .font(.body)
                        .lineLimit(1)

                    if recording.sourceType == .youtube {
                        Image(systemName: "play.rectangle.fill")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                }

                HStack(spacing: Theme.spacingXS) {
                    if let duration = recording.duration {
                        Text(formatDuration(duration))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text("·")
                            .foregroundStyle(.quaternary)
                    }
                    Text(recording.recordingDate, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if recording.sermonTitle != nil {
                    Text(recording.fileName)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityLabel("\(recording.displayName), \(recording.status.rawValue)")
    }

    @ViewBuilder
    private var statusIndicator: some View {
        let color = Theme.statusColor(for: recording.status)
        switch recording.status {
        case .transcribing, .generating:
            ProgressView()
                .controlSize(.small)
                .tint(color)
        default:
            Image(systemName: recording.statusIcon)
                .foregroundStyle(color)
                .imageScale(.small)
        }
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

// MARK: - Workspace

struct WorkspaceView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        if appState.selectedSection == .settings {
            SettingsView()
        } else if appState.selectedSection == .templates {
            TemplateListView()
        } else if appState.selectedSection == .speakers {
            SpeakersListView()
        } else if let recordingID = appState.selectedRecordingID {
            RecordingDetailView(recordingID: recordingID)
        } else {
            DropZoneView()
        }
    }
}

// MARK: - Drop Zone

struct DropZoneView: View {
    @Environment(AppState.self) private var appState
    @State private var isTargeted = false
    @State private var youtubeURL = ""

    var body: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "waveform")
                .font(.system(size: 48))
                .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.3))
                .symbolEffect(.bounce, value: isTargeted)

            Text("Drop audio files here")
                .font(.title2)
                .foregroundStyle(.secondary)

            Text("Supported: MP3, WAV, M4A, FLAC, AAC, AIFF, OGG")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Button("Choose File...") {
                openFilePicker()
            }
            .buttonStyle(.bordered)
            .keyboardShortcut("o", modifiers: .command)

            // YouTube import
            Divider()
                .padding(.horizontal, Theme.spacingXL)
                .padding(.vertical, Theme.spacingXS)

            HStack(spacing: Theme.spacingSM) {
                Image(systemName: "play.rectangle.fill")
                    .foregroundStyle(.red)
                TextField("Paste a YouTube URL...", text: $youtubeURL)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        submitYouTubeURL()
                    }
            }
            .frame(maxWidth: 400)

            if appState.isImportingYouTube {
                HStack(spacing: Theme.spacingSM) {
                    ProgressView()
                        .controlSize(.small)
                    Text(appState.youtubeImportProgress)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: Theme.radiusLG)
                .strokeBorder(
                    isTargeted ? Color.accentColor : Color.clear,
                    style: StrokeStyle(lineWidth: 2, dash: [8])
                )
                .padding(Theme.spacingLG)
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers: providers)
            return true
        }
    }

    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = AudioFileTypes.supportedContentTypes
        panel.allowsMultipleSelection = true
        panel.message = "Choose audio files to process"
        if panel.runModal() == .OK {
            for url in panel.urls {
                appState.importFile(url: url)
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) {
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { data, _ in
                guard let data = data as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                guard AudioFileTypes.isSupported(url: url) else { return }
                Task { @MainActor in
                    appState.importFile(url: url)
                }
            }
        }
    }

    private func submitYouTubeURL() {
        let trimmed = youtubeURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard YouTubeImporter.parseURL(trimmed) != nil else {
            youtubeURL = ""
            return
        }
        appState.importYouTubeURL(trimmed)
        youtubeURL = ""
    }
}

// MARK: - Recording Detail

struct RecordingDetailView: View {
    let recordingID: UUID
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query private var recordings: [Recording]
    @Query(sort: \Speaker.name) private var allSpeakers: [Speaker]
    @Query(sort: \Series.createdAt, order: .reverse) private var allSeries: [Series]
    @State private var selectedOutputIndex: Int = 0
    @State private var speakerSearchText = ""
    @State private var showSpeakerPopover = false
    @State private var showCreateSeries = false
    @State private var newSeriesName = ""

    var recording: Recording? {
        recordings.first { $0.id == recordingID }
    }

    var filteredSpeakers: [Speaker] {
        if speakerSearchText.isEmpty { return allSpeakers }
        return allSpeakers.filter { $0.name.localizedCaseInsensitiveContains(speakerSearchText) }
    }

    var body: some View {
        if let recording {
            VStack(alignment: .leading, spacing: 0) {
                // Header with metadata strip
                recordingHeader(recording)

                Divider()

                // Staleness banner
                if recording.outputsStale && !recording.outputs.isEmpty {
                    stalenessBanner(recording)
                    Divider()
                }

                // Transcript section
                if let transcript = recording.transcript {
                    transcriptSection(transcript)
                    Divider()
                }

                // Processing / pending indicator
                if recording.status == .pending || recording.status == .transcribing || recording.status == .generating {
                    processingBanner(recording)
                    Divider()
                }

                // Output tabs
                if !recording.outputs.isEmpty {
                    outputSection(recording)
                } else if recording.status == .complete {
                    ContentUnavailableView(
                        "No Outputs",
                        systemImage: "doc.text",
                        description: Text("No templates were enabled during processing.")
                    )
                }

                Spacer(minLength: 0)
            }
        } else {
            ContentUnavailableView("Recording not found", systemImage: "questionmark.circle")
        }
    }

    // MARK: - Header with Metadata Strip

    @ViewBuilder
    private func recordingHeader(_ recording: Recording) -> some View {
        VStack(alignment: .leading, spacing: Theme.spacingSM) {
            // Title row
            HStack(alignment: .center) {
                TextField("Sermon title", text: Binding(
                    get: { recording.sermonTitle ?? "" },
                    set: {
                        recording.sermonTitle = $0.isEmpty ? nil : $0
                        markStaleIfProcessed(recording)
                        try? modelContext.save()
                    }
                ))
                .font(.title2)
                .fontWeight(.semibold)
                .textFieldStyle(.plain)

                Spacer()

                // Status pill
                Label(recording.status.rawValue.capitalized, systemImage: recording.statusIcon)
                    .font(.caption)
                    .foregroundStyle(Theme.statusColor(for: recording.status))
                    .padding(.horizontal, Theme.spacingSM)
                    .padding(.vertical, Theme.spacingXS)
                    .background(Theme.statusColor(for: recording.status).opacity(0.1))
                    .clipShape(Capsule())

                if recording.status == .complete || recording.status == .completedWithErrors {
                    Menu {
                        Button("Copy as Plain Text") {
                            if let content = recording.outputs.first(where: { $0.status == .complete })?.content {
                                ExportService.copyAsPlainText(content)
                            }
                        }
                        Button("Copy as Markdown") {
                            if let content = recording.outputs.first(where: { $0.status == .complete })?.content {
                                ExportService.copyAsMarkdown(content)
                            }
                        }
                        Button("Copy as HTML") {
                            if let content = recording.outputs.first(where: { $0.status == .complete })?.content {
                                ExportService.copyAsHTML(content)
                            }
                        }
                        Button("Copy as Rich Text") {
                            if let content = recording.outputs.first(where: { $0.status == .complete })?.content {
                                ExportService.copyAsRichText(content)
                            }
                        }
                        Divider()
                        Button("Export All Outputs...") {
                            batchExportRecording(recording)
                        }
                    } label: {
                        Label("Copy as...", systemImage: "doc.on.doc")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                if recording.status == .error || recording.status == .completedWithErrors {
                    Button("Retry") {
                        appState.coordinator?.reprocess(recordingID: recording.id)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            // Compact metadata grid — two rows of labeled values
            Grid(alignment: .leading, horizontalSpacing: Theme.spacingLG, verticalSpacing: Theme.spacingXS) {
                GridRow {
                    metadataLabel("Speaker")
                    metadataLabel("Series")
                    metadataLabel("Date")
                }

                GridRow {
                    // Speaker — button that opens popover
                    Button {
                        showSpeakerPopover = true
                    } label: {
                        HStack(spacing: Theme.spacingXS) {
                            Text(recording.speakerName ?? recording.speaker?.name ?? "Add speaker")
                                .foregroundStyle(recording.speaker != nil || recording.speakerName != nil ? .primary : .tertiary)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .font(.body)
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showSpeakerPopover) {
                        speakerPopoverContent(recording)
                    }

                    // Series — inline picker styled as button
                    HStack(spacing: Theme.spacingXS) {
                        Picker("", selection: Binding(
                            get: { recording.series?.id },
                            set: { newID in
                                if let id = newID, let series = allSeries.first(where: { $0.id == id }) {
                                    recording.series = series
                                } else {
                                    recording.series = nil
                                }
                                markStaleIfProcessed(recording)
                                try? modelContext.save()
                            }
                        )) {
                            Text("None").tag(nil as UUID?)
                            ForEach(allSeries) { series in
                                Text(series.name).tag(series.id as UUID?)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()

                        Button {
                            showCreateSeries = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .popover(isPresented: $showCreateSeries) {
                            createSeriesPopover(recording)
                        }
                    }

                    // Date — inline date picker
                    DatePicker("", selection: Binding(
                        get: { recording.recordingDate },
                        set: {
                            recording.recordingDate = $0
                            markStaleIfProcessed(recording)
                            try? modelContext.save()
                        }
                    ), displayedComponents: .date)
                    .labelsHidden()
                    .fixedSize()
                }
            }

            if let sourceURL = recording.sourceURL {
                HStack(spacing: Theme.spacingXS) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                    Link(sourceURL, destination: URL(string: sourceURL)!)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .padding(.horizontal, Theme.spacingLG)
        .padding(.vertical, Theme.spacingMD)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(metadataAccessibilityLabel(recording))
    }

    @ViewBuilder
    private func metadataLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
    }

    // MARK: - Speaker Popover

    @ViewBuilder
    private func speakerPopoverContent(_ recording: Recording) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Search / freeform entry
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.tertiary)
                TextField("Search or type a name...", text: $speakerSearchText)
                    .textFieldStyle(.plain)
                    .onAppear {
                        speakerSearchText = recording.speakerName ?? recording.speaker?.name ?? ""
                    }
                    .onSubmit {
                        // Freeform entry on Return
                        let trimmed = speakerSearchText.trimmingCharacters(in: .whitespaces)
                        if !trimmed.isEmpty {
                            if let match = allSpeakers.first(where: { $0.name.lowercased() == trimmed.lowercased() }) {
                                recording.speaker = match
                                recording.speakerName = nil
                            } else {
                                recording.speaker = nil
                                recording.speakerName = trimmed
                            }
                            markStaleIfProcessed(recording)
                            try? modelContext.save()
                        }
                        showSpeakerPopover = false
                    }

                if !speakerSearchText.isEmpty {
                    Button {
                        speakerSearchText = ""
                        recording.speaker = nil
                        recording.speakerName = nil
                        markStaleIfProcessed(recording)
                        try? modelContext.save()
                        showSpeakerPopover = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Theme.spacingSM)

            Divider()

            // Roster speakers
            if filteredSpeakers.isEmpty && speakerSearchText.isEmpty {
                Text("No speakers in roster")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(Theme.spacingSM)
            } else {
                speakerList(recording)
            }

            if !speakerSearchText.isEmpty {
                let trimmed = speakerSearchText.trimmingCharacters(in: .whitespaces)
                let isKnown = allSpeakers.contains(where: { $0.name.lowercased() == trimmed.lowercased() })
                if !isKnown && !trimmed.isEmpty {
                    Divider()
                    Button {
                        recording.speaker = nil
                        recording.speakerName = trimmed
                        markStaleIfProcessed(recording)
                        try? modelContext.save()
                        showSpeakerPopover = false
                    } label: {
                        HStack(spacing: Theme.spacingXS) {
                            Image(systemName: "person.badge.plus")
                                .font(.caption)
                            Text("Use \"\(trimmed)\" as guest speaker")
                                .font(.callout)
                        }
                        .padding(Theme.spacingSM)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(width: 260)
    }

    @ViewBuilder
    private func speakerList(_ recording: Recording) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(filteredSpeakers, id: \.id) { speaker in
                    speakerRow(speaker, recording: recording)
                }
            }
        }
        .frame(maxHeight: 200)
    }

    @ViewBuilder
    private func speakerRow(_ speaker: Speaker, recording: Recording) -> some View {
        Button {
            recording.speaker = speaker
            recording.speakerName = nil
            speakerSearchText = speaker.name
            markStaleIfProcessed(recording)
            try? modelContext.save()
            showSpeakerPopover = false
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(speaker.name)
                        .font(.body)
                    if let title = speaker.title {
                        Text(title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if speaker.isPrimary {
                    Text("Primary")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Theme.spacingXS)
                        .padding(.vertical, 1)
                        .background(.quaternary)
                        .clipShape(Capsule())
                }
                if recording.speaker?.id == speaker.id {
                    Image(systemName: "checkmark")
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.spacingSM)
            .padding(.vertical, Theme.spacingXS)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Create Series Popover

    @ViewBuilder
    private func createSeriesPopover(_ recording: Recording) -> some View {
        VStack(spacing: Theme.spacingSM) {
            Text("New Series")
                .font(.headline)
            TextField("Series name", text: $newSeriesName)
                .textFieldStyle(.roundedBorder)
            HStack {
                Button("Cancel") {
                    newSeriesName = ""
                    showCreateSeries = false
                }
                .buttonStyle(.bordered)
                Button("Create") {
                    let series = Series(name: newSeriesName)
                    modelContext.insert(series)
                    recording.series = series
                    markStaleIfProcessed(recording)
                    try? modelContext.save()
                    newSeriesName = ""
                    showCreateSeries = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(newSeriesName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding()
        .frame(width: 250)
    }

    // MARK: - Staleness Banner

    @ViewBuilder
    private func stalenessBanner(_ recording: Recording) -> some View {
        HStack(spacing: Theme.spacingSM) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.statusPending)
            Text("Outputs may be outdated")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Regenerate") {
                appState.coordinator?.regenerateOutputs(recordingID: recording.id)
                recording.outputsStale = false
                try? modelContext.save()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Button("Dismiss") {
                recording.outputsStale = false
                try? modelContext.save()
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
        .padding(.horizontal, Theme.spacingLG)
        .padding(.vertical, Theme.spacingSM)
        .background(.ultraThinMaterial)
    }

    // MARK: - Helpers

    private func markStaleIfProcessed(_ recording: Recording) {
        if !recording.outputs.isEmpty && (recording.status == .complete || recording.status == .completedWithErrors) {
            recording.outputsStale = true
        }
    }

    private func computeSeriesPosition(_ recording: Recording) -> Int? {
        guard let series = recording.series else { return nil }
        let sorted = series.recordings.sorted { $0.recordingDate < $1.recordingDate }
        guard let index = sorted.firstIndex(where: { $0.id == recording.id }) else { return nil }
        return index + 1
    }

    private func metadataAccessibilityLabel(_ recording: Recording) -> String {
        var parts: [String] = []
        if let name = recording.speakerName ?? recording.speaker?.name {
            parts.append("Speaker: \(name)")
        }
        if let series = recording.series?.name {
            parts.append("Series: \(series)")
            if let pos = recording.seriesPosition {
                parts.append("Part \(pos)")
            }
        }
        parts.append(recording.recordingDate.formatted(date: .long, time: .omitted))
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private func transcriptSection(_ transcript: Transcript) -> some View {
        HStack(spacing: Theme.spacingSM) {
            Label("Transcript", systemImage: "text.alignleft")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("\(transcript.content.count) characters")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            Spacer()

            Button {
                ExportService.copyAsPlainText(transcript.content)
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .help("Copy transcript")

            Button {
                appState.inspectorContent = .transcript(transcript)
                appState.isInspectorVisible = true
            } label: {
                Label("View", systemImage: "sidebar.right")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, Theme.spacingLG)
        .padding(.vertical, Theme.spacingSM)
    }

    @ViewBuilder
    private func processingBanner(_ recording: Recording) -> some View {
        HStack(spacing: Theme.spacingSM) {
            if recording.status == .pending {
                ProgressView()
                    .controlSize(.small)
                if appState.isProcessing {
                    Text("Queued — another recording is processing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(appState.processingStage.isEmpty ? "Preparing to process..." : appState.processingStage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                if appState.processingProgress > 0 {
                    ProgressView(value: appState.processingProgress)
                        .progressViewStyle(.linear)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(appState.processingStage.isEmpty ? "Processing..." : appState.processingStage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, Theme.spacingLG)
        .padding(.vertical, Theme.spacingSM)
    }

    @ViewBuilder
    private func outputSection(_ recording: Recording) -> some View {
        let outputs = recording.outputs.sorted { ($0.template?.sortOrder ?? 0) < ($1.template?.sortOrder ?? 0) }

        VStack(spacing: 0) {
            // Tab bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(outputs.enumerated()), id: \.element.id) { index, output in
                        outputTab(output: output, index: index, isSelected: selectedOutputIndex == index)
                    }
                }
                .padding(.horizontal, Theme.spacingSM)
            }
            .padding(.top, Theme.spacingSM)

            Divider()

            // Content area
            if selectedOutputIndex < outputs.count {
                let output = outputs[selectedOutputIndex]
                outputContent(output)
            }
        }
    }

    @ViewBuilder
    private func outputTab(output: Output, index: Int, isSelected: Bool) -> some View {
        Button {
            selectedOutputIndex = index
            appState.selectedOutputID = output.id
            appState.inspectorContent = .output(output)
        } label: {
            HStack(spacing: Theme.spacingXS) {
                Circle()
                    .fill(Theme.statusColor(for: output.status))
                    .frame(width: 6, height: 6)

                Text(output.template?.name ?? "Output \(index + 1)")
                    .font(.caption)
                    .lineLimit(1)
            }
            .padding(.horizontal, Theme.spacingSM)
            .padding(.vertical, Theme.spacingXS)
            .background(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSM))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let content = output.content {
                Button("Copy as Plain Text") {
                    ExportService.copyAsPlainText(content)
                }

                Button("Copy as Markdown") {
                    ExportService.copyAsMarkdown(content)
                }

                Button("Copy as HTML") {
                    ExportService.copyAsHTML(content)
                }

                Button("Copy as Rich Text") {
                    ExportService.copyAsRichText(content)
                }

                Divider()

                Button("Export to File...") {
                    exportSingleOutput(output)
                }
            }

            if output.status == .error {
                Divider()
                Button("Retry This Output") {
                    // Individual output retry would need coordinator support
                }
            }
        }
    }

    @ViewBuilder
    private func outputContent(_ output: Output) -> some View {
        switch output.status {
        case .pending:
            ContentUnavailableView("Waiting", systemImage: "clock", description: Text("Queued for generation"))
        case .generating:
            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                if let content = output.content, !content.isEmpty {
                    ScrollView {
                        MarkdownContentView(content: content)
                            .padding(Theme.spacingMD)
                    }
                } else {
                    HStack {
                        ProgressView()
                            .controlSize(.small)
                        Text("Generating...")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        case .complete:
            if let content = output.content {
                VStack(spacing: 0) {
                    // Action bar
                    HStack(spacing: Theme.spacingSM) {
                        Spacer()

                        Button {
                            ExportService.copyAsPlainText(content)
                        } label: {
                            Label("Copy Text", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)

                        Button {
                            ExportService.copyAsMarkdown(content)
                        } label: {
                            Label("Copy Markdown", systemImage: "text.badge.checkmark")
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)

                        Button {
                            ExportService.copyAsRichText(content)
                        } label: {
                            Label("Copy Rich Text", systemImage: "doc.richtext")
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)

                        Button {
                            exportSingleOutput(output)
                        } label: {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)

                        Button {
                            appState.inspectorContent = .output(output)
                            appState.isInspectorVisible = true
                        } label: {
                            Image(systemName: "sidebar.right")
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Open in inspector")
                    }
                    .padding(.horizontal, Theme.spacingMD)
                    .padding(.vertical, Theme.spacingXS)

                    Divider()

                    ScrollView {
                        MarkdownContentView(content: content)
                            .padding(Theme.spacingMD)
                    }
                }
            }
        case .error:
            ContentUnavailableView {
                Label("Generation Failed", systemImage: "exclamationmark.triangle")
            } description: {
                if let error = output.error {
                    Text(error)
                }
            }
        }
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return String(format: "%d:%02d", mins, secs)
    }

    private func exportSingleOutput(_ output: Output) {
        let panel = NSSavePanel()
        let ext = output.template?.format == .markdown ? "md" : "txt"
        let name = ExportService.sanitizeFileName(output.template?.name ?? "output")
        panel.nameFieldStringValue = "\(name).\(ext)"
        if panel.runModal() == .OK, let url = panel.url {
            try? output.content?.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func batchExportRecording(_ recording: Recording) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.message = "Choose a folder to export outputs"
        if panel.runModal() == .OK, let url = panel.url {
            let exported = ExportService.batchExport(recording: recording, to: url)
            if !exported.isEmpty {
                NSWorkspace.shared.selectFile(exported.first?.path, inFileViewerRootedAtPath: url.path)
            }
        }
    }
}

// MARK: - Inspector

struct InspectorView: View {
    @Environment(AppState.self) private var appState
    @Query private var recordings: [Recording]

    private var selectedOutput: Output? {
        guard let outputID = appState.selectedOutputID,
              let recordingID = appState.selectedRecordingID,
              let recording = recordings.first(where: { $0.id == recordingID }) else { return nil }
        return recording.outputs.first { $0.id == outputID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch appState.inspectorContent {
            case .output(let output):
                inspectorOutputView(output)
            case .transcript(let transcript):
                inspectorTranscriptView(transcript)
            case .none:
                if let output = selectedOutput {
                    inspectorOutputView(output)
                } else {
                    VStack {
                        Spacer()
                        Text("Select an output tab or click the sidebar button to preview content here.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding()
                        Spacer()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func inspectorOutputView(_ output: Output) -> some View {
        VStack(alignment: .leading, spacing: Theme.spacingSM) {
            // Header
            HStack {
                Text(output.template?.name ?? "Output")
                    .font(.headline)
                Spacer()
                if let content = output.content {
                    Button {
                        ExportService.copyAsPlainText(content)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help("Copy to clipboard")
                }
            }
            .padding(.horizontal, Theme.spacingMD)
            .padding(.top, Theme.spacingMD)

            // Metadata
            HStack(spacing: Theme.spacingSM) {
                HStack(spacing: 3) {
                    Circle()
                        .fill(Theme.statusColor(for: output.status))
                        .frame(width: 6, height: 6)
                    Text(output.status.rawValue.capitalized)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if let backend = output.llmBackend {
                    Text("·")
                        .foregroundStyle(.quaternary)
                    Text(backend)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if let seconds = output.generationSeconds {
                    Text("·")
                        .foregroundStyle(.quaternary)
                    Text(String(format: "%.1fs", seconds))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, Theme.spacingMD)

            Divider()
                .padding(.top, Theme.spacingXS)

            // Content — markdown rendered
            if let content = output.content {
                ScrollView {
                    MarkdownContentView(content: content)
                        .textSelection(.enabled)
                        .padding(Theme.spacingMD)
                }
            }
        }
    }

    @ViewBuilder
    private func inspectorTranscriptView(_ transcript: Transcript) -> some View {
        VStack(alignment: .leading, spacing: Theme.spacingSM) {
            HStack {
                Text("Transcript")
                    .font(.headline)
                Spacer()
                Button {
                    ExportService.copyAsPlainText(transcript.content)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .help("Copy transcript")
            }
            .padding(.horizontal, Theme.spacingMD)
            .padding(.top, Theme.spacingMD)

            if !transcript.engine.isEmpty {
                Text("Engine: \(transcript.engine)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, Theme.spacingMD)
            }

            Divider()
                .padding(.top, Theme.spacingXS)

            ScrollView {
                Text(transcript.content)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.spacingMD)
            }
        }
    }
}

// MARK: - Template List

struct TemplateListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Template.sortOrder) private var templates: [Template]
    @State private var selectedTemplate: Template?
    @State private var showingPresetPicker = false
    @State private var showingImporter = false
    @State private var showingExporter = false
    @State private var exportPresetName: String?

    var body: some View {
        VStack(spacing: 0) {
            if templates.isEmpty {
                emptyState
            } else {
                templateList
            }
        }
        .navigationTitle("Templates")
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Menu {
                    Button("New Template") {
                        createNewTemplate()
                    }

                    Divider()

                    Menu("Install Preset") {
                        ForEach(PresetManager.availablePresets, id: \.self) { preset in
                            Button {
                                PresetManager.installPreset(preset, in: modelContext)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(preset.capitalized)
                                    Text("\(PresetManager.templateCount(for: preset)) templates")
                                        .font(.caption)
                                }
                            }
                        }
                    }

                    Divider()

                    Button("Import Preset...") {
                        importPreset()
                    }

                    if !templates.isEmpty {
                        Menu("Export Preset") {
                            let sources = Set(templates.compactMap(\.presetSource))
                            ForEach(Array(sources).sorted(), id: \.self) { source in
                                Button(source.capitalized) {
                                    exportPreset(source)
                                }
                            }
                            if templates.contains(where: { $0.presetSource == nil }) {
                                Button("Custom Templates") {
                                    exportCustomTemplates()
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $selectedTemplate) { template in
            NavigationStack {
                TemplateEditorView(template: template)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                selectedTemplate = nil
                            }
                        }
                    }
            }
            .frame(minWidth: 600, minHeight: 500)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Templates", systemImage: "doc.text")
        } description: {
            Text("Create your first template or install a preset pack.")
        } actions: {
            HStack(spacing: Theme.spacingSM) {
                ForEach(PresetManager.availablePresets, id: \.self) { preset in
                    Button(preset.capitalized) {
                        PresetManager.installPreset(preset, in: modelContext)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    @ViewBuilder
    private var templateList: some View {
        List {
            // Group by preset source
            let grouped = Dictionary(grouping: templates) { $0.presetSource ?? "Custom" }
            let sortedKeys = grouped.keys.sorted { a, b in
                if a == "Custom" { return false }
                if b == "Custom" { return true }
                return a < b
            }

            ForEach(sortedKeys, id: \.self) { key in
                Section(key.capitalized) {
                    ForEach(grouped[key] ?? []) { template in
                        templateRow(template)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func templateRow(_ template: Template) -> some View {
        Button {
            selectedTemplate = template
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: Theme.spacingXS) {
                    HStack(spacing: Theme.spacingSM) {
                        Text(template.name)
                            .font(.body)
                            .foregroundStyle(.primary)

                        if !template.enabled {
                            Text("Disabled")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.quaternary)
                                .clipShape(Capsule())
                        }
                    }

                    Text(template.format.rawValue)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { template.enabled },
                    set: { template.enabled = $0; try? modelContext.save() }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Edit") {
                selectedTemplate = template
            }

            Button("Duplicate") {
                let copy = Template(
                    name: "\(template.name) Copy",
                    prompt: template.prompt,
                    format: template.format,
                    enabled: template.enabled,
                    sortOrder: template.sortOrder + 1,
                    presetSource: template.presetSource
                )
                modelContext.insert(copy)
                try? modelContext.save()
            }

            Divider()

            Button("Delete", role: .destructive) {
                modelContext.delete(template)
                try? modelContext.save()
            }
        }
    }

    // MARK: - Actions

    private func createNewTemplate() {
        let maxSort = templates.map(\.sortOrder).max() ?? 0
        let template = Template(
            name: "New Template",
            prompt: "Given the following transcript, generate:\n\n{{transcript}}",
            format: .markdown,
            sortOrder: maxSort + 1
        )
        modelContext.insert(template)
        try? modelContext.save()
        selectedTemplate = template
    }

    private func importPreset() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose a preset pack JSON file"
        if panel.runModal() == .OK, let url = panel.url,
           let data = try? Data(contentsOf: url) {
            if let name = PresetManager.importPreset(from: data, in: modelContext) {
                // Successfully imported
                _ = name
            }
        }
    }

    private func exportPreset(_ source: String) {
        guard let data = PresetManager.exportPreset(source, from: modelContext) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(source)-preset.json"
        if panel.runModal() == .OK, let url = panel.url {
            try? data.write(to: url)
        }
    }

    private func exportCustomTemplates() {
        // Export templates without a preset source as "custom"
        let descriptor = FetchDescriptor<Template>(
            predicate: #Predicate<Template> { $0.presetSource == nil },
            sortBy: [SortDescriptor(\Template.sortOrder)]
        )
        guard let customs = try? modelContext.fetch(descriptor), !customs.isEmpty else { return }

        let exportable = PresetManager.ExportablePreset(
            name: "custom",
            version: 1,
            templates: customs.map { t in
                PresetManager.ExportableTemplate(
                    name: t.name,
                    prompt: t.prompt,
                    format: t.format.rawValue,
                    sortOrder: t.sortOrder
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(exportable) else { return }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "custom-preset.json"
        if panel.runModal() == .OK, let url = panel.url {
            try? data.write(to: url)
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query private var allSettings: [AppSettings]

    @State private var openaiKey: String = ""
    @State private var anthropicKey: String = ""
    @State private var showingAPIKey = false

    private var settings: AppSettings {
        allSettings.first ?? AppSettings.shared(in: modelContext)
    }

    var body: some View {
        Form {
            Section("Watch Folder") {
                HStack {
                    if let path = settings.watchFolderPath {
                        Image(systemName: "folder.fill")
                            .foregroundStyle(.secondary)
                        Text((path as NSString).lastPathComponent)
                            .lineLimit(1)
                        Text(path)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Text("Not set")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if settings.watchFolderPath != nil {
                        Button("Clear") {
                            appState.updateWatchFolder(path: nil, modelContext: modelContext)
                        }
                        .buttonStyle(.borderless)
                    }
                    Button("Choose...") {
                        chooseWatchFolder()
                    }
                }
            }

            Section("Transcription") {
                Picker("WhisperKit Model", selection: Binding(
                    get: { settings.whisperModelSize },
                    set: { settings.whisperModelSize = $0 }
                )) {
                    ForEach(WhisperModelSize.allCases, id: \.self) { size in
                        Text(size.displayName).tag(size)
                    }
                }
                .onChange(of: settings.whisperModelSize) { _, _ in
                    appState.reconfigureServices(modelContext: modelContext)
                }
            }

            Section("LLM Backend") {
                Picker("Backend", selection: Binding(
                    get: { settings.llmBackend },
                    set: { settings.llmBackend = $0 }
                )) {
                    ForEach(LLMBackend.allCases, id: \.self) { backend in
                        Text(backend.displayName).tag(backend)
                    }
                }
                .onChange(of: settings.llmBackend) { _, _ in
                    appState.reconfigureServices(modelContext: modelContext)
                }

                if settings.llmBackend == .mlx {
                    Picker("Model", selection: Binding(
                        get: { settings.mlxModelChoice },
                        set: { settings.mlxModelChoice = $0 }
                    )) {
                        ForEach(MLXModel.allCases, id: \.self) { model in
                            Text(model.displayName).tag(model)
                        }
                    }
                    .onChange(of: settings.mlxModelChoice) { _, _ in
                        appState.reconfigureServices(modelContext: modelContext)
                    }
                }

                if settings.llmBackend == .openai {
                    SecureField("OpenAI API Key", text: $openaiKey)
                        .onAppear { openaiKey = KeychainService.get(forService: "openai") ?? "" }
                        .onChange(of: openaiKey) { _, newValue in
                            if newValue.isEmpty {
                                KeychainService.delete(forService: "openai")
                            } else {
                                KeychainService.save(key: newValue, forService: "openai")
                            }
                        }
                }

                if settings.llmBackend == .anthropic {
                    SecureField("Anthropic API Key", text: $anthropicKey)
                        .onAppear { anthropicKey = KeychainService.get(forService: "anthropic") ?? "" }
                        .onChange(of: anthropicKey) { _, newValue in
                            if newValue.isEmpty {
                                KeychainService.delete(forService: "anthropic")
                            } else {
                                KeychainService.save(key: newValue, forService: "anthropic")
                            }
                        }
                }

                if settings.llmBackend == .ollama {
                    HStack {
                        Text("Ollama must be running locally")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        AsyncConnectionTest()
                    }
                }
            }

            Section("Church Details") {
                TextField("Church Name", text: Binding(
                    get: { settings.organizationName ?? "" },
                    set: { settings.organizationName = $0.isEmpty ? nil : $0 }
                ))
                .textFieldStyle(.roundedBorder)

                TextField("Website", text: Binding(
                    get: { settings.organizationWebsite ?? "" },
                    set: { settings.organizationWebsite = $0.isEmpty ? nil : $0 }
                ))
                .textFieldStyle(.roundedBorder)

                Text("Use {{church_name}} and {{website}} in your templates. Manage speakers in the Speakers section.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Global LLM Instructions") {
                TextEditor(text: Binding(
                    get: { settings.globalLLMInstructions ?? "" },
                    set: { settings.globalLLMInstructions = $0.isEmpty ? nil : $0 }
                ))
                .font(.body.monospaced())
                .frame(minHeight: 80)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSM))

                Text("These instructions are prepended to every LLM prompt. Use for style rules like \"never use emojis\" or \"always refer to Jon as Reverend Jon\".")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Templates") {
                Button("Reinstall Church Templates") {
                    PresetManager.installPreset("church", in: modelContext)
                }

                Text(PresetManager.presetDescription("church"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("General") {
                Toggle("Notifications", isOn: Bindable(settings).notificationsEnabled)
                Toggle("Launch at Login", isOn: Bindable(settings).launchAtLogin)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }

    private func chooseWatchFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder to watch for audio files"
        if panel.runModal() == .OK, let url = panel.url {
            appState.updateWatchFolder(path: url.path, modelContext: modelContext)
        }
    }
}

/// Async Ollama connection test button.
struct AsyncConnectionTest: View {
    @State private var status: ConnectionStatus = .untested

    enum ConnectionStatus {
        case untested, checking, connected, failed
    }

    var body: some View {
        Button {
            status = .checking
            Task {
                let provider = OllamaProvider(baseURL: URL(string: "http://localhost:11434")!)
                let available = await provider.isAvailable
                status = available ? .connected : .failed
            }
        } label: {
            switch status {
            case .untested: Text("Test Connection")
            case .checking: ProgressView().controlSize(.small)
            case .connected: Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed: Label("Not Connected", systemImage: "xmark.circle.fill").foregroundStyle(.red)
            }
        }
        .buttonStyle(.borderless)
    }
}
