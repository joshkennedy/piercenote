import XCTest
@testable import PierceNote

final class FolderWatcherTests: XCTestCase {
    private var watcher: FolderWatcher!
    private var tempDir: URL!

    override func setUp() {
        super.setUp()
        watcher = FolderWatcher()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        watcher.stopWatching()
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testSupportedExtensions() {
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("mp3"))
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("wav"))
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("m4a"))
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("flac"))
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("aac"))
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("aiff"))
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("ogg"))
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("webm"))
        XCTAssertTrue(FolderWatcher.supportedExtensions.contains("wma"))
        XCTAssertFalse(FolderWatcher.supportedExtensions.contains("txt"))
        XCTAssertFalse(FolderWatcher.supportedExtensions.contains("pdf"))
    }

    func testStartStopWatching() {
        XCTAssertFalse(watcher.isWatching)
        watcher.startWatching(path: tempDir.path)
        XCTAssertTrue(watcher.isWatching)
        XCTAssertEqual(watcher.watchPath, tempDir.path)
        watcher.stopWatching()
        XCTAssertFalse(watcher.isWatching)
    }

    func testIgnoresNonAudioFiles() {
        let expectation = XCTestExpectation(description: "Should not fire for .txt")
        expectation.isInverted = true

        watcher.onNewFile = { _ in
            expectation.fulfill()
        }
        watcher.startWatching(path: tempDir.path)

        // Create a non-audio file
        let txtFile = tempDir.appendingPathComponent("notes.txt")
        FileManager.default.createFile(atPath: txtFile.path, contents: Data("hello".utf8))

        wait(for: [expectation], timeout: 2.0)
    }

    func testDetectsNewAudioFile() {
        let expectation = XCTestExpectation(description: "Should detect new mp3")

        watcher.onNewFile = { url in
            XCTAssertTrue(url.path.hasSuffix(".mp3"))
            expectation.fulfill()
        }
        watcher.startWatching(path: tempDir.path)

        // Create an audio file after a small delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let mp3File = self.tempDir.appendingPathComponent("sermon.mp3")
            FileManager.default.createFile(atPath: mp3File.path, contents: Data(repeating: 0xFF, count: 1024))
        }

        wait(for: [expectation], timeout: 10.0)
    }

    func testIgnoresExistingFiles() {
        // Pre-create a file before watching starts
        let existingFile = tempDir.appendingPathComponent("old-sermon.mp3")
        FileManager.default.createFile(atPath: existingFile.path, contents: Data(repeating: 0xFF, count: 1024))

        let expectation = XCTestExpectation(description: "Should not fire for existing file")
        expectation.isInverted = true

        watcher.onNewFile = { _ in
            expectation.fulfill()
        }
        watcher.startWatching(path: tempDir.path)

        wait(for: [expectation], timeout: 3.0)
    }
}
