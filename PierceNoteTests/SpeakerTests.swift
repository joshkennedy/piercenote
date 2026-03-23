import XCTest
import SwiftData
@testable import PierceNote

@MainActor
final class SpeakerTests: XCTestCase {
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
        let speaker = Speaker(name: "Pastor Mike")
        XCTAssertEqual(speaker.name, "Pastor Mike")
        XCTAssertNil(speaker.title)
        XCTAssertNil(speaker.bio)
        XCTAssertFalse(speaker.isPrimary)
        XCTAssertTrue(speaker.recordings.isEmpty)
    }

    func testPersistence() throws {
        let speaker = Speaker(name: "Pastor Mike", title: "Lead Pastor", bio: "20 years of ministry.")
        context.insert(speaker)
        try context.save()

        let descriptor = FetchDescriptor<Speaker>()
        let fetched = try context.fetch(descriptor)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched.first?.name, "Pastor Mike")
        XCTAssertEqual(fetched.first?.title, "Lead Pastor")
        XCTAssertEqual(fetched.first?.bio, "20 years of ministry.")
    }

    func testSetPrimary() throws {
        let speaker1 = Speaker(name: "Speaker 1", isPrimary: true)
        let speaker2 = Speaker(name: "Speaker 2", isPrimary: false)
        context.insert(speaker1)
        context.insert(speaker2)
        try context.save()

        // speaker1 is primary
        XCTAssertTrue(speaker1.isPrimary)
        XCTAssertFalse(speaker2.isPrimary)

        // Set speaker2 as primary
        Speaker.setPrimary(speaker2, in: context)

        XCTAssertFalse(speaker1.isPrimary)
        XCTAssertTrue(speaker2.isPrimary)
    }

    func testPrimaryFetch() throws {
        let speaker = Speaker(name: "Primary", isPrimary: true)
        context.insert(speaker)
        try context.save()

        let primary = Speaker.primary(in: context)
        XCTAssertNotNil(primary)
        XCTAssertEqual(primary?.name, "Primary")
    }

    func testPrimaryFetchReturnsNilWhenNone() {
        let primary = Speaker.primary(in: context)
        XCTAssertNil(primary)
    }

    func testNameExists() throws {
        let speaker = Speaker(name: "Pastor Mike")
        context.insert(speaker)
        try context.save()

        XCTAssertTrue(Speaker.nameExists("Pastor Mike", in: context))
        XCTAssertTrue(Speaker.nameExists("pastor mike", in: context))
        XCTAssertFalse(Speaker.nameExists("Pastor Bob", in: context))
    }

    func testNameExistsExcluding() throws {
        let speaker = Speaker(name: "Pastor Mike")
        context.insert(speaker)
        try context.save()

        // Should not find itself when excluded
        XCTAssertFalse(Speaker.nameExists("Pastor Mike", excluding: speaker.id, in: context))
        // But should still find others
        let speaker2 = Speaker(name: "Pastor Bob")
        context.insert(speaker2)
        try context.save()
        XCTAssertTrue(Speaker.nameExists("Pastor Bob", excluding: speaker.id, in: context))
    }

    func testRecordingRelationship() throws {
        let speaker = Speaker(name: "Pastor Mike")
        let recording = Recording(filePath: "/test.m4a", fileName: "test")
        context.insert(speaker)
        context.insert(recording)
        recording.speaker = speaker
        try context.save()

        XCTAssertEqual(speaker.recordings.count, 1)
        XCTAssertEqual(recording.speaker?.name, "Pastor Mike")
    }

    func testDeleteNullifiesRecordings() throws {
        let speaker = Speaker(name: "Pastor Mike")
        let recording = Recording(filePath: "/test.m4a", fileName: "test")
        context.insert(speaker)
        context.insert(recording)
        recording.speaker = speaker
        try context.save()

        context.delete(speaker)
        try context.save()

        XCTAssertNil(recording.speaker)
    }
}
