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
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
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
                    .padding(4)
                    .background(.quaternary.opacity(0.3))
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                HStack {
                    Text("Variables: ")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    variableBadge("{{transcript}}")
                    variableBadge("{{filename}}")
                    variableBadge("{{date}}")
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
            Button("Insert {{transcript}}") {
                template.prompt += "{{transcript}}"
            }
            Button("Insert {{filename}}") {
                template.prompt += "{{filename}}"
            }
            Button("Insert {{date}}") {
                template.prompt += "{{date}}"
            }
        } label: {
            Image(systemName: "curlybraces")
        }
        .help("Insert Variable")
    }

    @ViewBuilder
    private func variableBadge(_ text: String) -> some View {
        Text(text)
            .font(.caption.monospaced())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    // MARK: - Preview Generation

    private func generatePreview() {
        isGeneratingPreview = true
        previewText = ""

        Task {
            // Find the most recent transcript
            let descriptor = FetchDescriptor<Transcript>(
                sortBy: [SortDescriptor(\Transcript.recording?.createdAt, order: .reverse)]
            )
            let transcripts = (try? modelContext.fetch(descriptor)) ?? []

            guard let transcript = transcripts.first else {
                previewText = "[No transcripts available. Process an audio file first to preview templates.]"
                isGeneratingPreview = false
                return
            }

            let interpolated = template.interpolatedPrompt(
                transcript: transcript.content,
                filename: transcript.recording?.fileName ?? "unknown",
                date: ProcessingCoordinator.currentDateString()
            )

            // Show interpolated prompt as preview (actual LLM generation would require coordinator)
            previewText = "--- Interpolated Prompt ---\n\n\(interpolated)"
            isGeneratingPreview = false
        }
    }
}
