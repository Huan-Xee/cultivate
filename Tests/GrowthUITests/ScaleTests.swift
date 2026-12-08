import AppKit
import GrowthCore
import ScreenCaptureKit
import XCTest
@testable import GrowthUI

final class ScaleTests: XCTestCase {
    @MainActor
    func testPercentEntryAndPreferencesRoundTrip() throws {
        let name = "GrowthScaleTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = PlantScaleSettings(defaults: defaults)
        XCTAssertEqual(settings.percent, 100)

        settings.setPercent(73)
        XCTAssertEqual(PlantScaleSettings(defaults: defaults).percent, 73)
        settings.applyInput(" １２７％ ")
        XCTAssertEqual(settings.percent, 127)
        for invalid in ["", "abc", "100.5", "12%5"] {
            settings.applyInput(invalid)
            XCTAssertEqual(settings.percent, 127)
        }
        settings.applyInput("300%")
        XCTAssertEqual(settings.percent, 200)
        settings.applyInput("1")
        XCTAssertEqual(settings.percent, 50)
        XCTAssertEqual(PlantScaleSettings(defaults: defaults).percent, 50)
    }

    @MainActor
    func testWindowZoomKeepsDrawingHitTargetsAndPotAligned() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let visible = try XCTUnwrap(NSScreen.main).visibleFrame
        let name = "GrowthScaleWindowTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: folder)
        }
        let preferences = DesktopPreferences(defaults)
        preferences.origin = NSPoint(x: floor(visible.midX - 120), y: visible.minY + 32)
        let settings = preferences.scaleSettings
        let model = GardenModel(file: GardenFile(url: folder.appendingPathComponent("garden.json")))
        defer { model.shutdown() }
        let savedFrame: CGRect
        do {
            let plant = PlantPanel(model: model, preferences: preferences)
            defer { plant.shutdown() }
            let size = BotanicalDrawing.size
            let drawing = BotanicalDrawing(.pothos, progress: 0)
            let foot = drawing.potBounds
            let baseline = plant.panel.frame.minY + size.height - foot.maxY
            let center = plant.panel.frame.minX + foot.midX
            plant.toggleControls()
            model.primary()
            let session = try XCTUnwrap(model.garden.active?.id)
            for percent in [50, 200, 137] {
                settings.setPercent(percent)
                try await Task.sleep(nanoseconds: 150_000_000)
                XCTAssertEqual(model.garden.active?.id, session)
                let factor = CGFloat(percent) / 100
                let frame = plant.panel.frame
                XCTAssertEqual(frame.width, size.width * factor, accuracy: 1)
                XCTAssertEqual(frame.height, size.height * factor, accuracy: 1)
                XCTAssertEqual(frame.minX + foot.midX * factor, center, accuracy: 1)
                XCTAssertEqual(frame.minY + (size.height - foot.maxY) * factor, baseline, accuracy: 1)
                XCTAssertTrue(plant.controls.isVisible)
                XCTAssertTrue(visible.contains(plant.controls.frame))
                let menuBottom = min(baseline, visible.maxY - plant.controls.frame.height)
                XCTAssertEqual(plant.controls.frame.minY, menuBottom, accuracy: 1)

                // Sample the same botanical coordinates in screen space and in the WindowServer raster.
                let samples = [(CGPoint(x: 148, y: 225), true), (CGPoint(x: 35, y: 212), false)]
                for (point, opaque) in samples {
                    let screen = CGPoint(x: frame.minX + point.x * factor,
                                         y: frame.minY + (size.height - point.y) * factor)
                    plant.refreshHitTesting(at: screen)
                    XCTAssertEqual(!plant.panel.ignoresMouseEvents, opaque)
                }
                if #available(macOS 14.4, *) {
                    let shareable = try await SCShareableContent.currentProcess
                    let window = try XCTUnwrap(shareable.windows.first { $0.windowID == plant.panel.windowNumber })
                    let config = SCStreamConfiguration()
                    config.width = Int(frame.width.rounded())
                    config.height = Int(frame.height.rounded())
                    config.showsCursor = false
                    config.includeChildWindows = false
                    config.ignoreShadowsSingleWindow = true
                    let image = try await SCScreenshotManager.captureImage(
                        contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
                    let bitmap = NSBitmapImageRep(cgImage: image)
                    for (point, opaque) in samples {
                        let pixel = try XCTUnwrap(bitmap.colorAt(x: Int(point.x * factor), y: Int(point.y * factor)))
                        XCTAssertEqual(pixel.alphaComponent, opaque ? 1 : 0, accuracy: 0.02)
                    }
                }
            }
            plant.controls.dismiss()
            let beforeDrag = plant.panel.frame
            let scale = CGFloat(settings.percent) / 100
            let handle = CGPoint(x: beforeDrag.minX + 148 * scale,
                                 y: beforeDrag.minY + (size.height - 225) * scale)
            plant.refreshHitTesting(at: handle)
            func send(_ type: NSEvent.EventType, at screen: CGPoint) throws {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: plant.panel.convertPoint(fromScreen: screen),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: plant.panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                plant.panel.sendEvent(event)
            }
            try send(.leftMouseDown, at: handle)
            try send(.leftMouseUp, at: handle)
            XCTAssertTrue(plant.controls.isVisible)
            plant.controls.dismiss()
            let drop = CGPoint(x: handle.x + 21, y: handle.y + 14)
            try send(.leftMouseDown, at: handle)
            try send(.leftMouseDragged, at: drop)
            try send(.leftMouseUp, at: drop)
            XCTAssertEqual(plant.panel.frame.minX, beforeDrag.minX + 21, accuracy: 1)
            XCTAssertEqual(plant.panel.frame.minY, beforeDrag.minY + 14, accuracy: 1)
            savedFrame = plant.panel.frame
        }
        let restored = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { restored.shutdown() }
        XCTAssertEqual(restored.panel.frame, savedFrame)
    }
}
