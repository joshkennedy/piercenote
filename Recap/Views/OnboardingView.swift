import SwiftUI
import SwiftData

/// 6-step onboarding flow for first launch.
struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query private var allSettings: [AppSettings]
    @State private var currentStep = 0

    private var settings: AppSettings {
        allSettings.first ?? AppSettings.shared(in: modelContext)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Progress dots
            HStack(spacing: Theme.spacingSM) {
                ForEach(0..<6, id: \.self) { step in
                    Circle()
                        .fill(step <= currentStep ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                        .animation(.easeInOut, value: currentStep)
                }
            }
            .padding(.top, Theme.spacingLG)

            Spacer()

            // Step content
            Group {
                switch currentStep {
                case 0: welcomeStep
                case 1: transcriptionStep
                case 2: presetStep
                case 3: llmStep
                case 4: watchFolderStep
                case 5: confirmationStep
                default: EmptyView()
                }
            }
            .transition(.asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            ))
            .animation(.easeInOut(duration: 0.3), value: currentStep)

            Spacer()

            // Navigation buttons
            HStack {
                if currentStep > 0 {
                    Button("Back") {
                        currentStep -= 1
                    }
                    .buttonStyle(.bordered)
                }

                Spacer()

                if currentStep < 5 {
                    Button("Continue") {
                        currentStep += 1
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Start Using Recap") {
                        completeOnboarding()
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, Theme.spacingXL)
            .padding(.bottom, Theme.spacingLG)
        }
        .frame(width: 560, height: 480)
    }

    // MARK: - Step 1: Welcome

    @ViewBuilder
    private var welcomeStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)

            Text("Welcome to Recap")
                .font(.largeTitle)
                .fontWeight(.bold)

            Text("Drop audio files, get content.")
                .font(.title3)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                featureRow(icon: "waveform", text: "Transcribe audio with WhisperKit")
                featureRow(icon: "text.badge.star", text: "Generate summaries, notes, and more")
                featureRow(icon: "folder.badge.gearshape", text: "Watch a folder for automatic processing")
                featureRow(icon: "lock.shield", text: "All processing can happen locally on your Mac")
            }
            .padding(.top, Theme.spacingSM)
        }
        .padding(.horizontal, Theme.spacingXL)
    }

    // MARK: - Step 2: Transcription Engine

    @ViewBuilder
    private var transcriptionStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "mic.badge.xmark")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("Transcription Model")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Choose a WhisperKit model. Larger models are more accurate but use more disk space and memory.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Picker("Model Size", selection: Bindable(settings).whisperModelSize) {
                ForEach(WhisperModelSize.allCases, id: \.self) { size in
                    Text(size.displayName).tag(size)
                }
            }
            .pickerStyle(.radioGroup)
            .padding(.top, Theme.spacingSM)

            Text("The model will be downloaded when you first process a file.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Theme.spacingXL)
    }

    // MARK: - Step 3: Preset Selection

    @ViewBuilder
    private var presetStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "doc.text.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("Choose a Preset")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Presets install ready-made templates for common use cases. You can customize them later.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(spacing: Theme.spacingSM) {
                ForEach(PresetManager.availablePresets, id: \.self) { preset in
                    presetCard(preset)
                }

                presetCard("custom", description: "Start with a blank slate and create your own templates")
            }
        }
        .padding(.horizontal, Theme.spacingXL)
    }

    @ViewBuilder
    private func presetCard(_ preset: String, description: String? = nil) -> some View {
        let isSelected = settings.activePreset == preset
        let desc = description ?? PresetManager.presetDescription(preset)

        Button {
            settings.activePreset = preset
            try? modelContext.save()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(preset.capitalized)
                            .font(.body)
                            .fontWeight(.medium)

                        if preset != "custom" {
                            Text("\(PresetManager.templateCount(for: preset)) templates")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text(desc)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(Theme.spacingSM)
            .background(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.3) : Color.secondary.opacity(0.15))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 4: LLM Configuration

    @ViewBuilder
    private var llmStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "cpu.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("AI Backend")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Choose how Recap generates content from your transcripts.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Picker("Backend", selection: Bindable(settings).llmBackend) {
                ForEach(LLMBackend.allCases, id: \.self) { backend in
                    Text(backend.displayName).tag(backend)
                }
            }
            .pickerStyle(.radioGroup)

            Group {
                switch settings.llmBackend {
                case .mlx:
                    Text("Runs entirely on your Mac using Apple Silicon. No internet required.")
                case .ollama:
                    Text("Requires Ollama running locally. Install from ollama.com.")
                case .openai:
                    Text("Requires an OpenAI API key. Content is sent to OpenAI servers.")
                case .anthropic:
                    Text("Requires an Anthropic API key. Content is sent to Anthropic servers.")
                }
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, Theme.spacingXL)
    }

    // MARK: - Step 5: Watch Folder

    @ViewBuilder
    private var watchFolderStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "folder.badge.gearshape")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("Watch Folder")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Recap can automatically process new audio files added to a folder. You can also drag and drop files manually.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let path = settings.watchFolderPath {
                HStack {
                    Image(systemName: "folder.fill")
                        .foregroundStyle(Color.accentColor)
                    Text((path as NSString).lastPathComponent)
                    Spacer()
                    Button("Change") { chooseWatchFolder() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                .padding(Theme.spacingSM)
                .background(.quaternary.opacity(0.3))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                Button("Choose Folder...") {
                    chooseWatchFolder()
                }
                .buttonStyle(.bordered)
            }

            Text("You can skip this and set it up later in Settings.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Theme.spacingXL)
    }

    // MARK: - Step 6: Confirmation

    @ViewBuilder
    private var confirmationStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)

            Text("You're All Set!")
                .font(.title2)
                .fontWeight(.semibold)

            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                summaryRow(label: "Transcription", value: settings.whisperModelSize.displayName)
                summaryRow(label: "Preset", value: settings.activePreset.capitalized)
                summaryRow(label: "AI Backend", value: settings.llmBackend.displayName)
                summaryRow(label: "Watch Folder", value: settings.watchFolderPath != nil
                    ? (settings.watchFolderPath! as NSString).lastPathComponent : "Not set")
            }
            .padding(Theme.spacingMD)
            .background(.quaternary.opacity(0.3))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(.horizontal, Theme.spacingXL)
    }

    // MARK: - Helpers

    @ViewBuilder
    private func featureRow(icon: String, text: String) -> some View {
        HStack(spacing: Theme.spacingSM) {
            Image(systemName: icon)
                .frame(width: 24)
                .foregroundStyle(Color.accentColor)
            Text(text)
                .font(.body)
        }
    }

    @ViewBuilder
    private func summaryRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
        }
        .font(.body)
    }

    private func chooseWatchFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a folder to watch for audio files"
        if panel.runModal() == .OK, let url = panel.url {
            settings.watchFolderPath = url.path
            try? modelContext.save()
        }
    }

    private func completeOnboarding() {
        // Install preset templates if a preset is selected
        if settings.activePreset != "custom" {
            PresetManager.installPreset(settings.activePreset, in: modelContext)
        }

        settings.onboardingComplete = true
        try? modelContext.save()
        appState.showOnboarding = false

        // Start watch folder if configured
        if let path = settings.watchFolderPath {
            appState.updateWatchFolder(path: path, modelContext: modelContext)
        }
    }
}
