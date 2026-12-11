import AppKit
import GrowthCore
import SwiftUI
import XCTest
@testable import GrowthUI

final class CabinetTests: XCTestCase {
    @MainActor
    func testTryingLockedItemsDuringFocusThenPlacingAnUnlockedCombination() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var fixture = GardenClock()
        fixture.start(at: 0)
        fixture.finish(at: GrowthConfig.cycle(.pothos))
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let plant = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { plant.shutdown(); model.shutdown() }

        func click(_ label: String, in window: NSWindow) async throws {
            try await Task.sleep(for: .milliseconds(150))
            let points = try await window.textLocations(label)
            try window.clickTestPoint(XCTUnwrap(points.first, label))
        }

        model.primary()
        let session = try XCTUnwrap(model.garden.active?.id)
        plant.toggleControls()
        try await click("打开收藏柜", in: plant.controls)
        let window = try XCTUnwrap(plant.cabinet.window)
        XCTAssertTrue(window.isVisible)
        XCTAssertFalse(plant.controls.isVisible)
        plant.cabinet.show()
        XCTAssertTrue(window === plant.cabinet.window)

        try await click("向日葵", in: window)
        try await click("事件视界盆", in: window)
        try await click("摆到桌面", in: window)
        let unlockHint = try await window.textLocations("1440")
        XCTAssertFalse(unlockHint.isEmpty)
        XCTAssertTrue(model.clock.running)
        XCTAssertEqual(model.garden.active?.id, session)
        XCTAssertEqual(model.garden.planter, .terracotta)
        XCTAssertEqual(model.garden.selected, .pothos)

        try await click("仙人掌", in: window)
        try await click("青花", in: window)
        model.primary() // Paused sessions retain the plant binding.
        try await click("摆到桌面", in: window)
        XCTAssertEqual(model.garden.active?.id, session)
        XCTAssertEqual(model.garden.planter, .terracotta)
        model.finish()
        try await click("摆到桌面", in: window)
        let saved = try file.load()
        XCTAssertEqual(saved.selected, .cactus)
        XCTAssertEqual(saved.planter, .porcelain)
        XCTAssertEqual(saved.progress(of: .cactus), 0)
        XCTAssertEqual(saved.history.last?.id, session)
        window.performClose(nil)
        XCTAssertNil(plant.cabinet.window)
    }

    @MainActor
    func testEveryMatureResponseMovesAndRestoresItsPixels() throws {
        func raster(_ plant: Species, growth: Double, phase: Double) throws -> Data {
            let drawing = BotanicalDrawing(plant, progress: growth, planter: .moon, motion: SpecimenMotion(phase: phase))
            let view = PlantCanvas(drawing: drawing).frame(width: 240, height: 264)
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: view).cgImage))
            XCTAssertEqual(bitmap.colorAt(x: 1, y: 1)?.alphaComponent, 0)
            return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        }
        for plant in Species.allCases {
            let still = try raster(plant, growth: 1, phase: 0)
            XCTAssertNotEqual(try raster(plant, growth: 1, phase: 0.47), still, plant.name)
            XCTAssertEqual(try raster(plant, growth: 1, phase: 1), still, plant.name)
            XCTAssertEqual(try raster(plant, growth: 0.9, phase: 0.47), try raster(plant, growth: 0.9, phase: 0), plant.name)
        }
    }

    @MainActor
    func testTapOnMatureFoliagePlaysOnceWithoutStartingFocus() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var fixture = GardenClock()
        fixture.start(at: 0)
        fixture.finish(at: GrowthConfig.cycle(.pothos))
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let plant = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { plant.shutdown(); model.shutdown() }
        let surface = plant.surface
        let host = try XCTUnwrap(surface.subviews.compactMap { $0 as? NSHostingView<PlantCanvas> }.first)
        func tap(_ local: CGPoint) throws {
            try plant.panel.clickTestPoint(surface.convert(local, to: nil))
        }
        let leaf = try XCTUnwrap(stride(from: 50.0, to: 180.0, by: 3).map { CGPoint(x: $0, y: 100) }
            .first(where: { surface.ink(at: $0) }))
        try tap(leaf)
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertEqual(host.rootView.drawing.motion.isMoving, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        XCTAssertFalse(plant.controls.isVisible)
        try await Task.sleep(for: .milliseconds(620))
        try tap(leaf)
        try await Task.sleep(for: .milliseconds(850))
        XCTAssertFalse(host.rootView.drawing.motion.isMoving)
        let down = surface.convert(leaf, to: nil)
        let drag = CGPoint(x: down.x - 18, y: down.y + 16)
        let oldFrame = plant.panel.frame
        for (type, point) in [(NSEvent.EventType.leftMouseDown, down), (.leftMouseDragged, drag), (.leftMouseUp, down)] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: plant.panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            plant.panel.sendEvent(event)
        }
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertNotEqual(plant.panel.frame, oldFrame)
        XCTAssertFalse(host.rootView.drawing.motion.isMoving)
        XCTAssertFalse(plant.controls.isVisible)
        try tap(CGPoint(x: 120, y: 225))
        XCTAssertTrue(plant.controls.isVisible)
        XCTAssertFalse(host.rootView.drawing.motion.isMoving)
        XCTAssertNil(model.garden.active)
        XCTAssertEqual(model.garden, fixture.garden)
    }
}
