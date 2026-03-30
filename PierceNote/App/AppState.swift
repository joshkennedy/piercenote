import SwiftUI
import SwiftData

/// Centralized observable app state (Chops pattern).
/// Injected via `.environment(appState)` at the app root.
@Observable
final class AppState {
    // MARK: - Navigation

    enum SidebarSection: Hashable {
        case recordings
        case templates
        case speakers
        case settings
    }

    /// What the inspector panel should display.
    enum InspectorContent {
        case output(Output)
        case transcript(Transcript)
        case none
    }

    var selectedSection: SidebarSection = .recordings
    var selectedRecordingID: UUID?
    var selectedOutputID: UUID?
    var isSidebarVisible: Bool = true
    var isInspectorVisible: Bool = false
    var inspectorContent: InspectorContent = .none

    // MARK: - Processing

    var isProcessing: Bool = false
    var currentRecordingName: String?
    var processingProgress: Double = 0
    var processingStage: String = ""
    var queueCount: Int = 0

    // MARK: - YouTube Import

    var isImportingYouTube: Bool = false
    var youtubeImportProgress: String = ""

    // MARK: - Folder Watcher

    var isWatching: Bool = false
    var watchFolderPath: String?

    // MARK: - Onboarding

    var showOnboarding: Bool = false

    // MARK: - Alerts

    var alertMessage: String?
    var showAlert: Bool = false

    // MARK: - Services (set up after modelContext is available)

    var coordinator: ProcessingCoordinator?
    var folderWatcher: FolderWatcher?

    func showError(_ message: String) {
        alertMessage = message
        showAlert = true
    }

    // MARK: - Setup

    /// Wire up coordinator and folder watcher with a model context.
    @MainActor
    func setup(modelContext: ModelContext) {
        guard coordinator == nil else { return }

        let coord = ProcessingCoordinator(modelContext: modelContext)
        coordinator = coord

        // UI state callbacks
        coord.onStateChange = { [weak self] id, status in
            guard let self else { return }
            self.queueCount = coord.queueCount
            switch status {
            case .transcribing, .generating:
                self.isProcessing = true
            case .complete, .completedWithErrors, .error:
                self.isProcessing = false
                self.currentRecordingName = nil
                self.processingProgress = 0
                self.processingStage = ""

                // Send notification
                if let recording = self.fetchRecording(id: id, context: modelContext) {
                    let settings = AppSettings.shared(in: modelContext)
                    if settings.notificationsEnabled {
                        if status == .error {
                            NotificationService.notifyProcessingError(
                                fileName: recording.fileName,
                                error: recording.error ?? "Unknown error"
                            )
                        } else {
                            NotificationService.notifyProcessingComplete(
                                fileName: recording.fileName,
                                outputCount: recording.outputs.filter { $0.status == .complete }.count
                            )
                        }
                    }
                }
            case .pending:
                break
            }
        }

        coord.onProgress = { [weak self] _, progress, message in
            self?.processingProgress = progress
            self?.processingStage = message
        }

        // Set up folder watcher
        let watcher = FolderWatcher()
        folderWatcher = watcher
        watcher.onNewFile = { [weak self] url in
            Task { @MainActor in
                self?.currentRecordingName = url.deletingPathExtension().lastPathComponent
                await coord.enqueue(fileURL: url)
                self?.queueCount = coord.queueCount
            }
        }

        // Start watching if a folder is configured
        let settings = AppSettings.shared(in: modelContext)
        if let path = settings.watchFolderPath {
            watcher.startWatching(path: path)
            isWatching = true
            watchFolderPath = path
        }

        // Request notification permission
        if settings.notificationsEnabled {
            NotificationService.requestPermission()
        }

        // Wire up transcription engine and LLM service
        configureServices(coordinator: coord, settings: settings)

        // Crash recovery
        Task {
            let recovered = await coord.recoverFromCrash()
            if recovered > 0 {
                self.queueCount = coord.queueCount
            }
        }
    }

    /// Rebuild and inject services based on current settings.
    @MainActor
    func configureServices(coordinator: ProcessingCoordinator, settings: AppSettings) {
        // Transcription engine
        let whisperService = WhisperKitService(modelSize: settings.whisperModelSize)
        coordinator.setTranscriptionEngine(whisperService)

        // LLM service
        let llm: LLMService = buildLLMService(backend: settings.llmBackend, mlxModel: settings.mlxModelChoice)
        coordinator.setLLMService(llm)
    }

    /// Reconfigure services after settings change (e.g., user switches LLM backend).
    @MainActor
    func reconfigureServices(modelContext: ModelContext) {
        guard let coordinator else { return }
        let settings = AppSettings.shared(in: modelContext)
        configureServices(coordinator: coordinator, settings: settings)
    }

    private func buildLLMService(backend: LLMBackend, mlxModel: MLXModel) -> LLMService {
        switch backend {
        case .mlx:
            return MLXProvider(modelChoice: mlxModel)
        case .ollama:
            return OllamaProvider()
        case .openai:
            return OpenAIProvider()
        case .anthropic:
            return AnthropicProvider()
        }
    }

    /// Import a file by enqueuing it for processing.
    @MainActor
    func importFile(url: URL) {
        guard let coordinator else { return }
        currentRecordingName = url.deletingPathExtension().lastPathComponent
        Task {
            await coordinator.enqueue(fileURL: url)
            queueCount = coordinator.queueCount
        }
    }

    /// Import from a YouTube URL (video or playlist).
    @MainActor
    func importYouTubeURL(_ urlString: String) {
        guard let coordinator else { return }
        isImportingYouTube = true
        youtubeImportProgress = "Starting YouTube import..."

        Task {
            let result = await coordinator.enqueueYouTubeImport(
                url: urlString,
                onImportProgress: { [weak self] current, total, title in
                    Task { @MainActor in
                        self?.youtubeImportProgress = "Importing video \(current) of \(total)..."
                    }
                }
            )

            isImportingYouTube = false
            queueCount = coordinator.queueCount

            if result.failed > 0 {
                let summary = "Imported \(result.imported) video(s). \(result.failed) failed."
                showError(summary)
            }
        }
    }

    /// Update watch folder path and restart watcher.
    @MainActor
    func updateWatchFolder(path: String?, modelContext: ModelContext) {
        let settings = AppSettings.shared(in: modelContext)
        settings.watchFolderPath = path
        try? modelContext.save()

        if let path {
            folderWatcher?.startWatching(path: path)
            isWatching = true
            watchFolderPath = path
        } else {
            folderWatcher?.stopWatching()
            isWatching = false
            watchFolderPath = nil
        }
    }

    // MARK: - Helpers

    @MainActor
    private func fetchRecording(id: UUID, context: ModelContext) -> Recording? {
        let descriptor = FetchDescriptor<Recording>(
            predicate: #Predicate { $0.id == id }
        )
        return try? context.fetch(descriptor).first
    }
}
