import SwiftUI
import SwiftData
import Sparkle

@main
struct PierceNoteApp: App {
    @State private var appState = AppState()
    private let updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
                .frame(minWidth: 960, minHeight: 600)
        }
        .modelContainer(for: [
            Recording.self,
            Transcript.self,
            Output.self,
            Template.self,
            AppSettings.self,
            Speaker.self,
            Series.self,
        ])
        .commands {
            SidebarCommands()
            AppCommands(appState: appState)
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: updaterController.updater)
            }
        }

        MenuBarExtra {
            MenuBarView()
                .environment(appState)
        } label: {
            Label("PierceNote", systemImage: appState.isProcessing ? "waveform.circle.fill" : "waveform.circle")
        }
        .menuBarExtraStyle(.menu)
    }
}

// MARK: - App Commands (keyboard shortcuts)

struct AppCommands: Commands {
    let appState: AppState

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Open Audio File...") {
                openFilePicker()
            }
            .keyboardShortcut("o", modifiers: .command)

            Divider()
        }

        CommandGroup(after: .sidebar) {
            Button("Toggle Inspector") {
                appState.isInspectorVisible.toggle()
            }
            .keyboardShortcut("i", modifiers: .command)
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
}

// MARK: - Menu Bar View

struct MenuBarView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if appState.isProcessing {
            if let name = appState.currentRecordingName {
                Text("Processing: \(name)")
            }
            Text("Stage: \(appState.processingStage)")
            Text("Progress: \(Int(appState.processingProgress * 100))%")
            Divider()
        }

        if appState.isWatching, let path = appState.watchFolderPath {
            Label("Watching: \((path as NSString).lastPathComponent)", systemImage: "eye")
        } else {
            Label("Not watching", systemImage: "eye.slash")
        }

        if appState.queueCount > 0 {
            Text("\(appState.queueCount) in queue")
        }

        Divider()

        Button("Open Recap") {
            NSApp.activate(ignoringOtherApps: true)
            if let window = NSApp.windows.first(where: { $0.isVisible }) {
                window.makeKeyAndOrderFront(nil)
            }
        }
        .keyboardShortcut("o", modifiers: [.command, .shift])

        Divider()

        Button("Quit Recap") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
