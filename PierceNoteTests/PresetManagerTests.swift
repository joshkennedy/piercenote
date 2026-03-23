import XCTest
@testable import PierceNote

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
        XCTAssertTrue(names.contains("Podcast Description"))
        XCTAssertTrue(names.contains("Extended Summary"))
    }

    func testUnknownPresetReturnsNil() {
        XCTAssertNil(PresetManager.presetTemplates(for: "nonexistent"))
    }

    func testAvailablePresetsOnlyChurch() {
        XCTAssertEqual(PresetManager.availablePresets, ["church"])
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

    func testChurchTemplatesUseSpeakerVariable() {
        let templates = PresetManager.presetTemplates(for: "church") ?? []
        let withSpeaker = templates.filter { $0.prompt.contains("{{speaker}}") }
        XCTAssertGreaterThan(withSpeaker.count, 0, "At least one church template should use {{speaker}}")
    }

    func testExportImportRoundTrip() {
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
        XCTAssertTrue(PresetManager.presetDescription("unknown").isEmpty)
    }

    func testTemplateCount() {
        XCTAssertEqual(PresetManager.templateCount(for: "church"), 6)
        XCTAssertEqual(PresetManager.templateCount(for: "unknown"), 0)
    }
}
