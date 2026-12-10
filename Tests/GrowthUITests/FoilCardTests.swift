import AppKit
import GrowthCore
import ScreenCaptureKit
import XCTest
@testable import GrowthUI

final class FoilCardTests: XCTestCase {
    func testDiagonalAndRepeatedDragsStayWithinTenDegrees() {
        let tilt = KeepsakeTilt(translation: CGSize(width: 1200, height: 900))
        XCTAssertEqual(hypot(tilt.pitch, tilt.yaw), 10, accuracy: 1e-8)
        XCTAssertEqual(tilt.pitch, -6, accuracy: 1e-8)
        XCTAssertEqual(tilt.yaw, 8, accuracy: 1e-8)
        XCTAssertEqual(KeepsakeTilt(translation: CGSize(width: 0, height: -15)).pitch, 1.5)
        XCTAssertEqual(KeepsakeTilt().yaw, 0)
    }

    @MainActor
    func testDraggedCardTiltsAndReturnsToOriginalWithoutMovingWindow() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Requires window capture") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var clock = GardenClock()
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-02T17:00:00+08:00"))
        for plant in [Species.pothos, .cactus, .sunflower] {
            clock.select(plant)
            clock.start(at: 0, date: date)
            let duration = GrowthConfig.cycle(plant)
            clock.finish(at: duration, date: date.addingTimeInterval(86_400 + duration))
        }
        try file.save(clock.garden)
        let model = GardenModel(file: file)
        let controller = PlantKeepsakeWindowController(model: model)
        controller.show(.sunflower)
        let window = try XCTUnwrap(controller.window)
        defer { window.close(); model.shutdown() }
        window.appearance = NSAppearance(named: .aqua)
        try await Task.sleep(nanoseconds: 200_000_000)
        let original = window.frame
        let center = CGPoint(x: original.width / 2, y: original.height / 2)

        func send(_ type: NSEvent.EventType, _ point: CGPoint) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
        func snapshot() async throws -> NSBitmapImageRep {
            let content = try await SCShareableContent.currentProcess
            let target = try XCTUnwrap(content.windows.first { $0.windowID == window.windowNumber })
            let config = SCStreamConfiguration()
            config.width = 2 * Int(original.width)
            config.height = 2 * Int(original.height)
            config.ignoreShadowsSingleWindow = true
            config.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: target),
                                                                   configuration: config)
            return NSBitmapImageRep(cgImage: image)
        }
        func export(_ rep: NSBitmapImageRep, _ name: String) throws {
            guard let dir = ProcessInfo.processInfo.environment["GROWTH_FLASH_EXPORT"] else { return }
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
        func changedSamples(_ first: NSBitmapImageRep, _ second: NSBitmapImageRep) -> Int {
            var changed = 0
            for y in stride(from: 35, to: first.pixelsHigh - 35, by: 14) {
                for x in stride(from: 35, to: first.pixelsWide - 35, by: 14) {
                    guard let a = first.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                          let b = second.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    let delta = abs(a.alphaComponent - b.alphaComponent)
                        + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent)
                    if delta > 0.1 { changed += 1 }
                }
            }
            return changed
        }

        let resting = try await snapshot()
        try export(resting, "keepsake-sunflower.png")
        try send(.leftMouseDown, center)
        let far = CGPoint(x: center.x + 130, y: center.y - 55)
        try send(.leftMouseDragged, far)
        try await Task.sleep(nanoseconds: 150_000_000)
        let tilted = try await snapshot()
        try export(tilted, "keepsake-tilted.png")
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            XCTAssertLessThan(changedSamples(resting, tilted), 12)
        } else {
            XCTAssertGreaterThan(changedSamples(resting, tilted), 80)
        }
        try send(.leftMouseUp, far)
        try await Task.sleep(nanoseconds: 1_100_000_000)
        let returned = try await snapshot()
        XCTAssertLessThan(changedSamples(resting, returned), 12)
        XCTAssertEqual(window.frame, original)

        let screen = try XCTUnwrap(window.screen).visibleFrame
        let header = CGPoint(x: original.width / 2, y: original.height - 53)
        try send(.leftMouseDown, header)
        let edge = CGPoint(x: screen.maxX - 1, y: screen.maxY - 1)
        try send(.leftMouseDragged, window.convertPoint(fromScreen: edge))
        try send(.leftMouseUp, window.convertPoint(fromScreen: edge))
        XCTAssertEqual(window.frame.maxX, screen.maxX, accuracy: 1)
        XCTAssertEqual(window.frame.maxY, screen.maxY, accuracy: 1)
        XCTAssertTrue(screen.contains(window.frame))

        window.setFrameOrigin(CGPoint(x: screen.minX - 90, y: screen.minY - 90))
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        XCTAssertTrue(screen.contains(window.frame))
    }
}
