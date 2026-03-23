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
                .modelContainer(for: [Recording.self, Transcript.self, Output.self, Template.self, AppSettings.self])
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

        Divider()

        List(selection: $appState.selectedSection) {
            Label("Templates", systemImage: "doc.text")
                .tag(AppState.SidebarSection.templates)
            Label("Settings", systemImage: "gear")
                .tag(AppState.SidebarSection.settings)
        }
        .listStyle(.sidebar)
        .frame(maxHeight: 80)

        // Status bar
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
            .padding(.bottom, Theme.spacingXS)
        }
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

            VStack(alignment: .leading, spacing: 2) {
                Text(recording.fileName)
                    .font(.body)
                    .lineLimit(1)

                HStack(spacing: Theme.spacingXS) {
                    Text(recording.createdAt, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if let duration = recording.duration {
                        Text("·")
                            .foregroundStyle(.quaternary)
                        Text(formatDuration(duration))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityLabel("\(recording.fileName), \(recording.status.rawValue)")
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 12)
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
}

// MARK: - Recording Detail

struct RecordingDetailView: View {
    let recordingID: UUID
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query private var recordings: [Recording]
    @State private var selectedOutputIndex: Int = 0
    @State private var isTranscriptExpanded = false

    var recording: Recording? {
        recordings.first { $0.id == recordingID }
    }

    var body: some View {
        if let recording {
            VStack(alignment: .leading, spacing: 0) {
                // Header
                recordingHeader(recording)

                Divider()

                // Transcript section
                if let transcript = recording.transcript {
                    transcriptSection(transcript)
                    Divider()
                }

                // Processing indicator
                if recording.status == .transcribing || recording.status == .generating {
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

    @ViewBuilder
    private func recordingHeader(_ recording: Recording) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(recording.fileName)
                    .font(.title2)
                    .fontWeight(.semibold)

                HStack(spacing: Theme.spacingSM) {
                    Label(recording.status.rawValue.capitalized, systemImage: recording.statusIcon)
                        .font(.caption)
                        .foregroundStyle(Theme.statusColor(for: recording.status))

                    if let duration = recording.duration {
                        Text("·")
                            .foregroundStyle(.quaternary)
                        Text(formatDuration(duration))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text("·")
                        .foregroundStyle(.quaternary)
                    Text(recording.createdAt, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if recording.status == .complete || recording.status == .completedWithErrors {
                Menu {
                    Button("Copy as Plain Text") {
                        if let content = recording.outputs.first(where: { $0.status == .complete })?.content {
                            ExportService.copyAsPlainText(content)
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
        .padding(.horizontal, Theme.spacingLG)
        .padding(.vertical, Theme.spacingMD)
    }

    @ViewBuilder
    private func transcriptSection(_ transcript: Transcript) -> some View {
        DisclosureGroup(isExpanded: $isTranscriptExpanded) {
            ScrollView {
                Text(transcript.content)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.spacingSM)
            }
            .frame(maxHeight: 200)
            .background(.quaternary.opacity(0.3))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        } label: {
            HStack {
                Label("Transcript", systemImage: "text.alignleft")
                    .font(.headline)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(transcript.content, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("Copy transcript")
            }
        }
        .padding(.horizontal, Theme.spacingLG)
        .padding(.vertical, Theme.spacingSM)
    }

    @ViewBuilder
    private func processingBanner(_ recording: Recording) -> some View {
        HStack(spacing: Theme.spacingSM) {
            ProgressView(value: appState.processingProgress)
                .progressViewStyle(.linear)

            Text(appState.processingStage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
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
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(Theme.statusColor(for: output.status))
                    .frame(width: 6, height: 6)

                Text(output.template?.name ?? "Output \(index + 1)")
                    .font(.caption)
                    .lineLimit(1)
            }
            .padding(.horizontal, Theme.spacingSM)
            .padding(.vertical, 6)
            .background(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6))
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
                        Text(content)
                            .font(.body)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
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
                ScrollView {
                    Text(content)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.spacingMD)
                }
                .contextMenu {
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
        VStack(alignment: .leading, spacing: Theme.spacingMD) {
            Text("Output Preview")
                .font(.headline)
                .padding(.top, Theme.spacingMD)

            if let output = selectedOutput {
                // Output metadata
                VStack(alignment: .leading, spacing: Theme.spacingSM) {
                    if let templateName = output.template?.name {
                        Label(templateName, systemImage: "doc.text")
                            .font(.subheadline)
                    }

                    HStack {
                        Circle()
                            .fill(Theme.statusColor(for: output.status))
                            .frame(width: 8, height: 8)
                        Text(output.status.rawValue.capitalized)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let backend = output.llmBackend {
                        Label(backend, systemImage: "cpu")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if let seconds = output.generationSeconds {
                        Label(String(format: "%.1fs", seconds), systemImage: "timer")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider()

                // Preview
                if let content = output.content {
                    ScrollView {
                        Text(content)
                            .font(.caption)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                Text("Select an output to preview")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal, Theme.spacingMD)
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
                Picker("WhisperKit Model", selection: Bindable(settings).whisperModelSize) {
                    ForEach(WhisperModelSize.allCases, id: \.self) { size in
                        Text(size.displayName).tag(size)
                    }
                }
            }

            Section("LLM Backend") {
                Picker("Backend", selection: Bindable(settings).llmBackend) {
                    ForEach(LLMBackend.allCases, id: \.self) { backend in
                        Text(backend.displayName).tag(backend)
                    }
                }

                if settings.llmBackend == .mlx {
                    Picker("Model", selection: Bindable(settings).mlxModelChoice) {
                        ForEach(MLXModel.allCases, id: \.self) { model in
                            Text(model.displayName).tag(model)
                        }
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

            Section("General") {
                Toggle("Notifications", isOn: Bindable(settings).notificationsEnabled)
                Toggle("Launch at Login", isOn: Bindable(settings).launchAtLogin)
            }

            Section("Preset") {
                Picker("Active Preset", selection: Bindable(settings).activePreset) {
                    Text("Church").tag("church")
                    Text("Podcast").tag("podcast")
                    Text("Meeting").tag("meeting")
                    Text("Custom").tag("custom")
                }

                Button("Install Preset Templates") {
                    PresetManager.installPreset(settings.activePreset, in: modelContext)
                }
                .disabled(settings.activePreset == "custom")

                Text(PresetManager.presetDescription(settings.activePreset))
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
