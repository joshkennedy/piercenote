import SwiftUI
import SwiftData

/// 7-step onboarding flow for first launch.
struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query private var allSettings: [AppSettings]
    @State private var currentStep = 0
    @State private var modelDownloadProgress: Double = 0
    @State private var isDownloadingModel = false
    @State private var modelDownloadError: String?
    @State private var modelDownloadComplete = false
    @State private var churchName: String = ""
    @State private var churchWebsite: String = ""
    @State private var speakerName: String = ""
    @State private var speakerTitle: String = ""
    @State private var speakerBio: String = ""
    @State private var addedSpeakers: [(name: String, title: String?, isPrimary: Bool)] = []
    @State private var showSkipWarning = false

    private var settings: AppSettings {
        allSettings.first ?? AppSettings.shared(in: modelContext)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Progress dots
            HStack(spacing: Theme.spacingSM) {
                ForEach(0..<7, id: \.self) { step in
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
                case 2: churchStep
                case 3: llmStep
                case 4: modelDownloadStep
                case 5: watchFolderStep
                case 6: confirmationStep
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
                        if currentStep == 5 && settings.llmBackend != .mlx {
                            currentStep = 3 // Skip download step going back
                        } else {
                            currentStep -= 1
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isDownloadingModel)
                }

                Spacer()

                if currentStep == 2 {
                    // Church step: Skip and Continue buttons
                    Button("Skip") {
                        if addedSpeakers.isEmpty && speakerName.trimmingCharacters(in: .whitespaces).isEmpty {
                            showSkipWarning = true
                        } else {
                            saveChurchDetails()
                            currentStep += 1
                        }
                    }
                    .buttonStyle(.bordered)
                    .alert("No Speaker Added", isPresented: $showSkipWarning) {
                        Button("Skip Anyway") {
                            saveChurchDetails()
                            currentStep += 1
                        }
                        Button("Go Back", role: .cancel) { }
                    } message: {
                        Text("Without a speaker, generated content will use a placeholder name. You can add speakers later.")
                    }

                    Button("Continue") {
                        saveChurchDetails()
                        savePendingSpeaker()
                        currentStep += 1
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(speakerName.trimmingCharacters(in: .whitespaces).isEmpty && addedSpeakers.isEmpty)
                } else if currentStep < 6 {
                    Button(currentStep == 4 && !modelDownloadComplete && settings.llmBackend == .mlx ? "Download & Continue" : "Continue") {
                        if currentStep == 3 && settings.llmBackend != .mlx {
                            currentStep = 5 // Skip download step for non-MLX
                        } else if currentStep == 4 && !modelDownloadComplete && settings.llmBackend == .mlx {
                            startModelDownload()
                        } else {
                            currentStep += 1
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isDownloadingModel)
                } else {
                    Button("Start Using PierceNote") {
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

    // MARK: - Step 0: Welcome

    @ViewBuilder
    private var welcomeStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)

            Text("Welcome to PierceNote")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))

            Text("Drop audio files, get content.")
                .font(.system(.title3, design: .rounded))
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

    // MARK: - Step 1: Transcription Engine

    @ViewBuilder
    private var transcriptionStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "mic.badge.xmark")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("Transcription Model")
                .font(.system(.title2, design: .rounded, weight: .semibold))

            Text("Choose a WhisperKit model. Larger models are more accurate but use more disk space and memory.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Picker("Model Size", selection: Binding(
                get: { settings.whisperModelSize },
                set: { settings.whisperModelSize = $0; try? modelContext.save() }
            )) {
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

    // MARK: - Step 2: Your Church

    @ViewBuilder
    private var churchStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "building.columns.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("Your Church")
                .font(.system(.title2, design: .rounded, weight: .semibold))

            Text("Tell us about your church so generated content can be personalized.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                TextField("Church Name", text: $churchName)
                    .textFieldStyle(.roundedBorder)

                TextField("Website", text: $churchWebsite)
                    .textFieldStyle(.roundedBorder)

                Divider()
                    .padding(.vertical, Theme.spacingXS)

                Text("Primary Speaker")
                    .font(.headline)

                TextField("Speaker Name", text: $speakerName)
                    .textFieldStyle(.roundedBorder)

                TextField("e.g., Lead Pastor", text: $speakerTitle)
                    .textFieldStyle(.roundedBorder)

                TextField("e.g., Pastor Mike has served at Grace Community since 2015...", text: $speakerBio, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)

                HStack {
                    Button {
                        savePendingSpeaker()
                    } label: {
                        Label("Add another speaker", systemImage: "plus")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(speakerName.trimmingCharacters(in: .whitespaces).isEmpty)

                    Spacer()
                }

                if !addedSpeakers.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.spacingXS) {
                        ForEach(Array(addedSpeakers.enumerated()), id: \.offset) { index, speaker in
                            HStack(spacing: Theme.spacingXS) {
                                Image(systemName: speaker.isPrimary ? "star.fill" : "person.fill")
                                    .font(.caption2)
                                    .foregroundStyle(speaker.isPrimary ? .yellow : .secondary)
                                Text(speaker.name)
                                    .font(.caption)
                                if let title = speaker.title, !title.isEmpty {
                                    Text("(\(title))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(Theme.spacingXS)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSM))
                }
            }
        }
        .padding(.horizontal, Theme.spacingXL)
    }

    private func savePendingSpeaker() {
        let trimmedName = speakerName.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return }

        let isPrimary = addedSpeakers.isEmpty
        let trimmedTitle = speakerTitle.trimmingCharacters(in: .whitespaces)
        let trimmedBio = speakerBio.trimmingCharacters(in: .whitespaces)

        // Save to SwiftData immediately
        let speaker = Speaker(
            name: trimmedName,
            title: trimmedTitle.isEmpty ? nil : trimmedTitle,
            bio: trimmedBio.isEmpty ? nil : trimmedBio,
            isPrimary: isPrimary
        )
        modelContext.insert(speaker)
        try? modelContext.save()

        addedSpeakers.append((
            name: trimmedName,
            title: trimmedTitle.isEmpty ? nil : trimmedTitle,
            isPrimary: isPrimary
        ))

        // Clear fields for next speaker
        speakerName = ""
        speakerTitle = ""
        speakerBio = ""
    }

    private func saveChurchDetails() {
        let trimmedName = churchName.trimmingCharacters(in: .whitespaces)
        let trimmedWebsite = churchWebsite.trimmingCharacters(in: .whitespaces)
        settings.organizationName = trimmedName.isEmpty ? nil : trimmedName
        settings.organizationWebsite = trimmedWebsite.isEmpty ? nil : trimmedWebsite
        try? modelContext.save()
    }

    // MARK: - Step 3: LLM Configuration

    @ViewBuilder
    private var llmStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "cpu.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("AI Backend")
                .font(.system(.title2, design: .rounded, weight: .semibold))

            Text("Choose how PierceNote generates content from your transcripts.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Picker("Backend", selection: Binding(
                get: { settings.llmBackend },
                set: { settings.llmBackend = $0; try? modelContext.save() }
            )) {
                ForEach(LLMBackend.allCases, id: \.self) { backend in
                    Text(backend.displayName).tag(backend)
                }
            }
            .pickerStyle(.radioGroup)

            if settings.llmBackend == .mlx {
                Picker("Model", selection: Binding(
                    get: { settings.mlxModelChoice },
                    set: { settings.mlxModelChoice = $0; try? modelContext.save() }
                )) {
                    ForEach(MLXModel.allCases, id: \.self) { model in
                        Text(model.displayName).tag(model)
                    }
                }
                .pickerStyle(.radioGroup)
                .padding(.top, Theme.spacingXS)
            }

            Group {
                switch settings.llmBackend {
                case .mlx:
                    Text("Runs entirely on your Mac using Apple Silicon. No internet required after download.")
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

    // MARK: - Step 4: Model Download

    @ViewBuilder
    private var modelDownloadStep: some View {
        VStack(spacing: Theme.spacingMD) {
            if isDownloadingModel {
                ProgressView(value: modelDownloadProgress) {
                    Text("Downloading \(settings.mlxModelChoice.displayName)")
                        .font(.title3)
                        .fontWeight(.semibold)
                }
                .progressViewStyle(.linear)
                .padding(.horizontal, Theme.spacingXL)

                Text("\(Int(modelDownloadProgress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Text("This may take a few minutes depending on your connection.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            } else if modelDownloadComplete {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.green)

                Text("Model Ready!")
                    .font(.system(.title2, design: .rounded, weight: .semibold))

                Text("\(settings.mlxModelChoice.displayName) is downloaded and ready to use.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            } else if let error = modelDownloadError {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.orange)

                Text("Download Failed")
                    .font(.system(.title2, design: .rounded, weight: .semibold))

                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button("Try Again") {
                    startModelDownload()
                }
                .buttonStyle(.bordered)
            } else {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(Color.accentColor)

                Text("Download AI Model")
                    .font(.system(.title2, design: .rounded, weight: .semibold))

                Text("PierceNote needs to download \(settings.mlxModelChoice.displayName) to generate content locally on your Mac.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Text("The model will be cached locally so this only happens once.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, Theme.spacingXL)
    }

    private func startModelDownload() {
        isDownloadingModel = true
        modelDownloadError = nil
        modelDownloadProgress = 0

        Task {
            do {
                let provider = MLXProvider(modelChoice: settings.mlxModelChoice)
                try await provider.loadModel { progress in
                    Task { @MainActor in
                        modelDownloadProgress = progress
                    }
                }
                // Unload immediately — we just wanted to download/cache
                provider.unloadModel()
                modelDownloadComplete = true
            } catch {
                modelDownloadError = error.localizedDescription
            }
            isDownloadingModel = false
        }
    }

    // MARK: - Step 5: Watch Folder

    @ViewBuilder
    private var watchFolderStep: some View {
        VStack(spacing: Theme.spacingMD) {
            Image(systemName: "folder.badge.gearshape")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)

            Text("Watch Folder")
                .font(.system(.title2, design: .rounded, weight: .semibold))

            Text("PierceNote can automatically process new audio files added to a folder. You can also drag and drop files manually.")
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
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusMD))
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
                .font(.system(.title2, design: .rounded, weight: .semibold))

            VStack(alignment: .leading, spacing: Theme.spacingSM) {
                summaryRow(label: "Transcription", value: settings.whisperModelSize.displayName)
                summaryRow(label: "Church", value: settings.organizationName ?? "Not set")
                summaryRow(label: "AI Backend", value: settings.llmBackend.displayName)
                summaryRow(label: "Watch Folder", value: settings.watchFolderPath != nil
                    ? (settings.watchFolderPath! as NSString).lastPathComponent : "Not set")
            }
            .padding(Theme.spacingMD)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusMD))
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
        // Auto-install church preset
        PresetManager.installPreset("church", in: modelContext)

        settings.onboardingComplete = true
        try? modelContext.save()
        appState.showOnboarding = false

        // Start watch folder if configured
        if let path = settings.watchFolderPath {
            appState.updateWatchFolder(path: path, modelContext: modelContext)
        }
    }
}
