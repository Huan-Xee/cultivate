import GrowthCore
import SwiftUI
import XCTest
@testable import GrowthUI

final class FocusCalendarTests: XCTestCase {
    @MainActor
    func testOpeningCalendarDisplaysTodaysFocusAndKeepsPausedSession() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = GardenFile(url: directory.appendingPathComponent("garden.json"))
        let noon = try XCTUnwrap(FocusDates.local.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        var fixture = GardenClock()
        fixture.start(at: 0, date: noon)
        fixture.pause(at: 4_500, date: noon.addingTimeInterval(4_500))
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let controller = FocusCalendarWindowController(model: model)
        defer { controller.close(); model.shutdown() }
        controller.show()
        let window = try XCTUnwrap(controller.window)
        controller.show()
        XCTAssertTrue(window === controller.window)
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(window.title, "专注日历")
        try await Task.sleep(for: .milliseconds(250))
        let times = try await window.textLocations("01:15:00")
        XCTAssertFalse(times.isEmpty)
        XCTAssertEqual(model.garden, fixture.garden)
        XCTAssertFalse(model.clock.running)
        window.performClose(nil)
        XCTAssertNil(controller.window)
    }

    @MainActor
    func testPlantStagesAreDistinctAtDailyThresholds() throws {
        XCTAssertNil(FocusPlant.stage(for: 0))
        XCTAssertEqual(FocusPlant.stage(for: 899.99), 0)
        XCTAssertEqual(FocusPlant.stage(for: 7_201), 4)
        var frames = Set<Data>()
        for (index, seconds) in [0.25, 900, 1_800, 3_600, 7_200].enumerated() {
            let stage = try XCTUnwrap(FocusPlant.stage(for: seconds))
            XCTAssertEqual(stage, index)
            let icon = FocusPlant(stage: stage).frame(width: 34, height: 34)
            let image = try XCTUnwrap(ImageRenderer(content: icon).cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            frames.insert(try XCTUnwrap(bitmap.representation(using: .png, properties: [:])))
        }
        XCTAssertEqual(frames.count, 5)
    }

    @MainActor
    func testCompletingSessionTransfersDailySubtotalWithoutDoubleCounting() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = GardenFile(url: directory.appendingPathComponent("garden.json"))
        let noon = try XCTUnwrap(FocusDates.local.date(from: DateComponents(year: 2026, month: 8, day: 5, hour: 12)))
        var fixture = GardenClock()
        fixture.start(at: 0, date: noon)
        fixture.finish(at: 3_600, date: noon.addingTimeInterval(3_600))
        fixture.select(.cactus)
        fixture.start(at: 3_700, date: noon.addingTimeInterval(3_700))
        fixture.pause(at: 3_705.5, date: noon.addingTimeInterval(3_705.5))
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        defer { model.shutdown() }
        let data = FocusCalendarData(model)
        let initial = data.day("2026-08-05")
        XCTAssertEqual(initial.byPlant, [.pothos: 3_600, .cactus: 5.5])
        model.finish()
        XCTAssertEqual(data.day("2026-08-05"), initial)
        XCTAssertEqual(model.clock.focusSeconds, initial.seconds)
    }
}
