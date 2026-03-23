import XCTest
import SwiftData
@testable import PierceNote

@MainActor
final class SeriesTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUp() {
        super.setUp()
        let schema = Schema([Recording.self, Transcript.self, Output.self, Template.self, AppSettings.self, Speaker.self, Series.self])
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try! ModelContainer(for: schema, configurations: config)
        context = ModelContext(container)
    }

    override func tearDown() {
        container = nil
        context = nil
        super.tearDown()
    }

    func testDefaultValues() {
        let series = Series(name: "Faith Series")
        XCTAssertEqual(series.name, "Faith Series")
        XCTAssertNil(series.seriesDescription)
        XCTAssertTrue(series.recordings.isEmpty)
    }

    func testPersistence() throws {
        let series = Series(name: "Hope Series", seriesDescription: "A series about hope.")
        context.insert(series)
        try context.save()

        let descriptor = FetchDescriptor<Series>()
        let fetched = try context.fetch(descriptor)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.name, "Hope Series")
        XCTAssertEqual(fetched.first?.seriesDescription, "A series about hope.")
    }

    func testRecordingRelationship() throws {
        let series = Series(name: "Test Series")
        let recording1 = Recording(filePath: "/a.m4a", fileName: "a")
        let recording2 = Recording(filePath: "/b.m4a", fileName: "b")
        context.insert(series)
        context.insert(recording1)
        context.insert(recording2)

        recording1.series = series
        recording2.series = series
        try context.save()

        XCTAssertEqual(series.recordings.count, 2)
        XCTAssertEqual(recording1.series?.name, "Test Series")
    }

    func testDeleteNullifiesRecordings() throws {
        let series = Series(name: "Test Series")
        let recording = Recording(filePath: "/a.m4a", fileName: "a")
        context.insert(series)
        context.insert(recording)
        recording.series = series
        try context.save()

        context.delete(series)
        try context.save()

        XCTAssertNil(recording.series)
    }
}
