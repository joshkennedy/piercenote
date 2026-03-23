import XCTest
@testable import Recap

final class PresetManagerTests: XCTestCase {
    func testChurchPresetHasTemplates() {
        let templates = PresetManager.presetTemplates(for: "church")
        XCTAssertNotNil(templates)
        XCTAssertEqual(templates?.count, 6)

        let names = templates?.map(\.name) ?? []
        XCTAssertTrue(names.contains("Sermon Notes"))
        XCTAssertTrue(names.contains("Bulletin Summary"))
        XCTAssertTrue(names.contains("Small Group Guide"))
        XCTAssertTrue(names.contains("YouTube Description"))
    }

    func testPodcastPresetHasTemplates() {
        let templates = PresetManager.presetTemplates(for: "podcast")
        XCTAssertNotNil(templates)
        XCTAssertEqual(templates?.count, 5)

        let names = templates?.map(\.name) ?? []
        XCTAssertTrue(names.contains("Show Notes"))
        XCTAssertTrue(names.contains("Social Media Posts"))
        XCTAssertTrue(names.contains("Blog Post"))
    }

    func testMeetingPresetHasTemplates() {
        let templates = PresetManager.presetTemplates(for: "meeting")
        XCTAssertNotNil(templates)
        XCTAssertEqual(templates?.count, 3)

        let names = templates?.map(\.name) ?? []
        XCTAssertTrue(names.contains("Action Items"))
        XCTAssertTrue(names.contains("Meeting Summary"))
        XCTAssertTrue(names.contains("Key Decisions"))
    }

    func testUnknownPresetReturnsNil() {
        XCTAssertNil(PresetManager.presetTemplates(for: "nonexistent"))
    }

    func testAllPresetsHavePresetSource() {
        for preset in PresetManager.availablePresets {
            let templates = PresetManager.presetTemplates(for: preset) ?? []
            for template in templates {
                XCTAssertEqual(template.presetSource, preset, "\(template.name) missing preset source")
            }
        }
    }

    func testAllPresetsHaveSortOrders() {
        for preset in PresetManager.availablePresets {
            let templates = PresetManager.presetTemplates(for: preset) ?? []
            let orders = templates.map(\.sortOrder)
            // Sort orders should be sequential starting from 0
            XCTAssertEqual(orders, Array(0..<templates.count), "\(preset) has non-sequential sort orders")
        }
    }

    func testAllPromptsContainTranscriptVariable() {
        for preset in PresetManager.availablePresets {
            let templates = PresetManager.presetTemplates(for: preset) ?? []
            for template in templates {
                XCTAssertTrue(
                    template.prompt.contains("{{transcript}}"),
                    "\(preset)/\(template.name) missing {{transcript}} variable"
                )
            }
        }
    }

    func testExportImportRoundTrip() {
        // Create exportable preset manually
        let exportable = PresetManager.ExportablePreset(
            name: "test",
            version: 1,
            templates: [
                PresetManager.ExportableTemplate(
                    name: "Test Template",
                    prompt: "Test prompt with {{transcript}}",
                    format: "markdown",
                    sortOrder: 0
                ),
            ]
        )

        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(exportable) else {
            XCTFail("Failed to encode preset")
            return
        }

        // Verify it decodes back
        let decoder = JSONDecoder()
        guard let decoded = try? decoder.decode(PresetManager.ExportablePreset.self, from: data) else {
            XCTFail("Failed to decode preset")
            return
        }

        XCTAssertEqual(decoded.name, "test")
        XCTAssertEqual(decoded.templates.count, 1)
        XCTAssertEqual(decoded.templates.first?.name, "Test Template")
        XCTAssertEqual(decoded.templates.first?.format, "markdown")
    }

    func testPresetDescriptions() {
        XCTAssertFalse(PresetManager.presetDescription("church").isEmpty)
        XCTAssertFalse(PresetManager.presetDescription("podcast").isEmpty)
        XCTAssertFalse(PresetManager.presetDescription("meeting").isEmpty)
        XCTAssertTrue(PresetManager.presetDescription("unknown").isEmpty)
    }

    func testTemplateCount() {
        XCTAssertEqual(PresetManager.templateCount(for: "church"), 6)
        XCTAssertEqual(PresetManager.templateCount(for: "podcast"), 5)
        XCTAssertEqual(PresetManager.templateCount(for: "meeting"), 3)
        XCTAssertEqual(PresetManager.templateCount(for: "unknown"), 0)
    }
}
