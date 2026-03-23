import SwiftUI
import SwiftData

/// Full-featured template editor with live preview.
struct TemplateEditorView: View {
    @Bindable var template: Template
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var showPreview = false
    @State private var previewText = ""
    @State private var isGeneratingPreview = false

    var body: some View {
        HSplitView {
            // Editor
            editorPanel
                .frame(minWidth: 400)

            // Preview (when toggled)
            if showPreview {
                previewPanel
                    .frame(minWidth: 300)
            }
        }
        .frame(minWidth: showPreview ? 800 : 500, minHeight: 500)
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Button {
                    showPreview.toggle()
                } label: {
                    Image(systemName: showPreview ? "eye.fill" : "eye")
                }
                .help("Toggle Preview")

                variableMenu
            }
        }
        .navigationTitle("Edit Template")
    }

    // MARK: - Editor Panel

    @ViewBuilder
    private var editorPanel: some View {
        Form {
            Section("Template Info") {
                TextField("Name", text: $template.name)

                Picker("Format", selection: $template.format) {
                    Text("Markdown").tag(OutputFormat.markdown)
                    Text("Plain Text").tag(OutputFormat.plaintext)
                }

                Toggle("Enabled", isOn: $template.enabled)

                if let source = template.presetSource {
                    HStack {
                        Text("Preset")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(source.capitalized)
                            .font(.caption)
                            .padding(.horizontal, Theme.spacingSM)
                            .padding(.vertical, Theme.spacingXS)
                            .background(.quaternary)
                            .clipShape(Capsule())
                    }
                }
            }

            Section("Prompt") {
                TextEditor(text: $template.prompt)
                    .font(.body.monospaced())
                    .frame(minHeight: 250)
                    .scrollContentBackground(.hidden)
                    .padding(Theme.spacingXS)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSM))

                VStack(alignment: .leading, spacing: Theme.spacingSM) {
                    ForEach(TemplateContext.availableVariables, id: \.category) { group in
                        HStack(spacing: Theme.spacingXS) {
                            Text(group.category)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .frame(width: 55, alignment: .trailing)

                            ForEach(group.variables, id: \.token) { variable in
                                Button {
                                    template.prompt += variable.token
                                } label: {
                                    Text(variable.token)
                                        .font(.caption.monospaced())
                                        .padding(.horizontal, Theme.spacingXS)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.1))
                                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSM))
                                }
                                .buttonStyle(.plain)
                                .help(variable.name)
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: template.name) { _, _ in try? modelContext.save() }
        .onChange(of: template.prompt) { _, _ in try? modelContext.save() }
        .onChange(of: template.format) { _, _ in try? modelContext.save() }
        .onChange(of: template.enabled) { _, _ in try? modelContext.save() }
    }

    // MARK: - Preview Panel

    @ViewBuilder
    private var previewPanel: some View {
        VStack(alignment: .leading, spacing: Theme.spacingSM) {
            HStack {
                Text("Preview")
                    .font(.headline)

                Spacer()

                Button {
                    generatePreview()
                } label: {
                    if isGeneratingPreview {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Generate", systemImage: "play.fill")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isGeneratingPreview)
            }
            .padding(.horizontal, Theme.spacingMD)
            .padding(.top, Theme.spacingSM)

            Divider()

            if previewText.isEmpty && !isGeneratingPreview {
                ContentUnavailableView {
                    Label("No Preview", systemImage: "eye.slash")
                } description: {
                    Text("Click Generate to preview this template against the most recent transcript.")
                }
            } else {
                ScrollView {
                    Text(previewText)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.spacingMD)
                }
            }
        }
        .background(.background)
    }

    // MARK: - Variable Insertion Menu

    private var variableMenu: some View {
        Menu {
            ForEach(TemplateContext.availableVariables, id: \.category) { group in
                Section(group.category) {
                    ForEach(group.variables, id: \.token) { variable in
                        Button("Insert \(variable.token)") {
                            template.prompt += variable.token
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "curlybraces")
        }
        .help("Insert Variable")
    }

    // MARK: - Preview Generation

    private func generatePreview() {
        isGeneratingPreview = true
        previewText = ""

        Task {
            // Find the most recent transcript — fetch all and sort in memory
            // because SwiftData doesn't support sorting on optional relationship keypaths
            let descriptor = FetchDescriptor<Transcript>()
            var transcripts = (try? modelContext.fetch(descriptor)) ?? []
            transcripts.sort { ($0.recording?.createdAt ?? .distantPast) > ($1.recording?.createdAt ?? .distantPast) }

            guard let transcript = transcripts.first else {
                previewText = "[No transcripts available. Process an audio file first to preview templates.]"
                isGeneratingPreview = false
                return
            }

            let recording = transcript.recording
            let settings = AppSettings.shared(in: modelContext)
            let context = TemplateContext(
                transcript: transcript.content,
                filename: recording?.fileName ?? "unknown",
                date: ProcessingCoordinator.currentDateString(),
                churchName: settings.organizationName,
                website: settings.organizationWebsite,
                speaker: recording?.speakerName ?? recording?.speaker?.name,
                speakerTitle: recording?.speakerTitle ?? recording?.speaker?.title,
                speakerBio: recording?.speakerBio ?? recording?.speaker?.bio,
                seriesName: recording?.seriesName ?? recording?.series?.name,
                seriesPosition: recording?.seriesPosition
            )
            var interpolated = template.interpolatedPrompt(context: context)
            if let globalInstructions = settings.globalLLMInstructions, !globalInstructions.isEmpty {
                interpolated = "IMPORTANT INSTRUCTIONS:\n\(globalInstructions)\n\n\(interpolated)"
            }

            previewText = "--- Interpolated Prompt ---\n\n\(interpolated)"
            isGeneratingPreview = false
        }
    }
}
