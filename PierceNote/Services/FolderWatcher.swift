import Foundation

/// Watches a folder for new audio files using DispatchSource (with polling fallback for network volumes).
/// Reports new files via the `onNewFile` callback after verifying file stability.
@Observable
final class FolderWatcher {
    private(set) var isWatching = false
    private(set) var watchPath: String?
    private(set) var isNetworkVolume = false

    var onNewFile: ((URL) -> Void)?

    private var dispatchSource: DispatchSourceFileSystemObject?
    private var fileDescriptor: Int32 = -1
    private var pollingTimer: Timer?
    private var knownFiles: Set<String> = []

    /// Debounce interval before considering a file stable.
    private let debounceInterval: TimeInterval = 0.5

    /// Polling interval for network volumes.
    private let pollingInterval: TimeInterval = 5.0

    /// Supported audio extensions.
    static let supportedExtensions: Set<String> = ["mp3", "wav", "m4a", "flac", "aac", "aiff", "ogg", "webm", "wma"]

    func startWatching(path: String) {
        stopWatching()
        watchPath = path

        // Snapshot existing files so we don't re-process them
        knownFiles = scanExistingFiles(at: path)

        isNetworkVolume = checkIfNetworkVolume(path: path)
        if isNetworkVolume {
            startPolling(path: path)
        } else {
            startDispatchSource(path: path)
        }
        isWatching = true
    }

    func stopWatching() {
        dispatchSource?.cancel()
        dispatchSource = nil
        if fileDescriptor >= 0 {
            close(fileDescriptor)
            fileDescriptor = -1
        }
        pollingTimer?.invalidate()
        pollingTimer = nil
        isWatching = false
    }

    // MARK: - DispatchSource (local volumes)

    private func startDispatchSource(path: String) {
        fileDescriptor = open(path, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: .write,
            queue: .global(qos: .utility)
        )

        source.setEventHandler { [weak self] in
            self?.checkForNewFiles(at: path)
        }

        source.setCancelHandler { [weak self] in
            if let fd = self?.fileDescriptor, fd >= 0 {
                close(fd)
                self?.fileDescriptor = -1
            }
        }

        dispatchSource = source
        source.resume()
    }

    // MARK: - Polling (network volumes)

    private func startPolling(path: String) {
        pollingTimer = Timer.scheduledTimer(withTimeInterval: pollingInterval, repeats: true) { [weak self] _ in
            self?.checkForNewFiles(at: path)
        }
    }

    // MARK: - File Detection

    private func checkForNewFiles(at path: String) {
        let currentFiles = scanExistingFiles(at: path)
        let newFiles = currentFiles.subtracting(knownFiles)

        for filePath in newFiles {
            let url = URL(fileURLWithPath: filePath)
            // Verify file stability: wait until size stops changing
            verifyFileStability(url: url) { [weak self] stableURL in
                self?.knownFiles.insert(stableURL.path)
                self?.onNewFile?(stableURL)
            }
        }

        // Update known files (handles deletions too)
        knownFiles = currentFiles
    }

    private func scanExistingFiles(at path: String) -> Set<String> {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(atPath: path) else { return [] }

        return Set(contents.compactMap { name in
            let ext = (name as NSString).pathExtension.lowercased()
            guard Self.supportedExtensions.contains(ext) else { return nil }
            return (path as NSString).appendingPathComponent(name)
        })
    }

    /// Wait until file size is stable (not still being written).
    private func verifyFileStability(url: URL, completion: @escaping (URL) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            var previousSize: UInt64 = 0
            var stableCount = 0

            for _ in 0..<60 { // Max 30 seconds (60 × 0.5s)
                let currentSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? UInt64) ?? 0
                if currentSize == previousSize && currentSize > 0 {
                    stableCount += 1
                    if stableCount >= 2 { // Stable for 1 second
                        DispatchQueue.main.async { completion(url) }
                        return
                    }
                } else {
                    stableCount = 0
                }
                previousSize = currentSize
                Thread.sleep(forTimeInterval: 0.5)
            }

            // File never stabilized — report it anyway
            DispatchQueue.main.async { completion(url) }
        }
    }

    // MARK: - Network Volume Detection

    private func checkIfNetworkVolume(path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey]) else { return false }
        return !(values.volumeIsLocal ?? true)
    }

    deinit {
        stopWatching()
    }
}
