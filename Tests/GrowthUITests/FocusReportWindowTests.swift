import AppKit
import GrowthCore
import XCTest
@testable import GrowthUI

final class FocusReportWindowTests: XCTestCase {
    @MainActor
    func testPNGExportsIncludeArtworkAndBothTimelines() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let end = try XCTUnwrap(FocusDates.local.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 16)))
        var clock = GardenClock()
        clock.start(at: 0, date: end.addingTimeInterval(-3_600))
        clock.finish(at: 3_600, date: end)
        var images = Set<Data>()
        for period in ReportPeriod.allCases {
            let report = FocusReport(garden: clock.garden, period: period, date: end)
            let url = folder.appendingPathComponent(period.rawValue + ".png")
            try FocusReportPoster(report: report).exportPNG(to: url)
            let png = try Data(contentsOf: url)
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: png))
            XCTAssertEqual(bitmap.pixelsWide, 1_200)
            XCTAssertGreaterThan(bitmap.pixelsHigh, 900)
            XCTAssertEqual(bitmap.colorAt(x: 5, y: 5)?.alphaComponent, 1)
            XCTAssertNotEqual(bitmap.colorAt(x: 6, y: 6), bitmap.colorAt(x: 6, y: 420))
            images.insert(png)
        }
        XCTAssertEqual(images.count, 2)
    }

    @MainActor
    func testReportNavigationPreservesPausedSession() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = GardenFile(url: directory.appendingPathComponent("garden.json"))
        let date = try XCTUnwrap(FocusDates.local.date(from: DateComponents(year: 2024, month: 2, day: 18, hour: 14)))
        var fixture = GardenClock()
        fixture.start(at: 0, date: date)
        fixture.pause(at: 90.25, date: date.addingTimeInterval(90.25))
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let controller = FocusReportWindow(model: model)
        defer { controller.close(); model.shutdown() }
        controller.show(date: date)
        let window = try XCTUnwrap(controller.window)
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(controller.report?.days.count, 7)
        controller.choose(.month)
        XCTAssertEqual(controller.report?.days.count, 29)
        controller.move(by: -1)
        XCTAssertEqual(controller.report?.seconds, 0)
        controller.move(by: 1)
        XCTAssertEqual(controller.report?.seconds, 90.25)
        XCTAssertEqual(model.garden, fixture.garden)
        XCTAssertFalse(model.clock.running)
        controller.close()
        XCTAssertNil(controller.window)
    }
}
