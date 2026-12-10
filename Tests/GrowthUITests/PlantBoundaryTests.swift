import AppKit
import GrowthCore
import XCTest
@testable import GrowthUI

final class PlantBoundaryTests: XCTestCase {
    func testCrossingToAnotherDisplayAndFittingItsVisibleArea() {
        let left = CGRect(x: -800, y: 80, width: 800, height: 460)
        let right = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let screens = [right, left]
        let from = CGRect(x: 0, y: 80, width: 480, height: 528)
        XCTAssertEqual(PlantWindowPlacement.screenIndex(for: from, pointer: CGPoint(x: -1, y: 200), screens: screens), 1)
        XCTAssertEqual(PlantWindowPlacement.screenIndex(for: from, pointer: CGPoint(x: 1, y: 200), screens: screens), 0)
        let spanning = CGRect(x: -350, y: 125, width: 480, height: 400)
        XCTAssertEqual(PlantWindowPlacement.screenIndex(for: spanning, pointer: nil, screens: screens), 1)
        XCTAssertNil(PlantWindowPlacement.screenIndex(for: spanning.offsetBy(dx: -2000, dy: 0), pointer: nil, screens: screens))

        let visible = CGRect(x: -760, y: 80, width: 760, height: 420)
        let fitted = PlantWindowPlacement.fittedSize(from.size, in: visible)
        XCTAssertEqual(fitted.height, visible.height)
        XCTAssertEqual(fitted.width, from.width * visible.height / from.height, accuracy: 0.5)
        let clamped = PlantWindowPlacement.clamped(CGRect(origin: CGPoint(x: -900, y: 250), size: fitted), to: visible)
        XCTAssertTrue(visible.contains(clamped))
        XCTAssertEqual(clamped.origin, visible.origin)
    }

    @MainActor
    func testDraggingToFourCornersAndRestoringClippedFrame() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let screen = try XCTUnwrap(NSScreen.main)
        let visible = screen.visibleFrame
        let name = "GrowthBoundaryTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: folder)
        }
        let preferences = DesktopPreferences(defaults)
        // A v1.5 position with just part of its pot on the visible desktop.
        preferences.origin = NSPoint(x: visible.maxX - 120, y: visible.minY - 20)
        let model = GardenModel(file: GardenFile(url: folder.appendingPathComponent("garden.json")))
        let plant = PlantPanel(model: model, preferences: preferences)
        defer { plant.shutdown(); model.shutdown() }
        let panel = plant.panel
        XCTAssertTrue(visible.contains(panel.frame))
        XCTAssertEqual(preferences.origin, panel.frame.origin)

        func send(_ type: NSEvent.EventType, at point: CGPoint) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: panel.convertPoint(fromScreen: point),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            panel.sendEvent(event)
        }
        for percent in [50, 200] {
            preferences.scaleSettings.setPercent(percent)
            XCTAssertTrue(visible.contains(panel.frame))
            for x in [visible.minX + 1, visible.maxX - 1] {
                for y in [visible.minY + 1, visible.maxY - 1] {
                    let grab = panel.convertPoint(toScreen: CGPoint(x: panel.frame.width / 2, y: panel.frame.height * 0.13))
                    plant.refreshHitTesting(at: grab)
                    let corner = CGPoint(x: x, y: y)
                    try send(.leftMouseDown, at: grab)
                    try send(.leftMouseDragged, at: corner)
                    XCTAssertTrue(visible.contains(panel.frame))
                    XCTAssertEqual(x < visible.midX ? panel.frame.minX : panel.frame.maxX,
                                   x < visible.midX ? visible.minX : visible.maxX, accuracy: 1)
                    XCTAssertEqual(y < visible.midY ? panel.frame.minY : panel.frame.maxY,
                                   y < visible.midY ? visible.minY : visible.maxY, accuracy: 1)
                    try send(.leftMouseUp, at: corner)
                    XCTAssertEqual(preferences.origin, panel.frame.origin)
                }
            }
        }
    }
}
