import AppKit
import GrowthCore
import SwiftUI
import XCTest
@testable import GrowthUI

final class DesktopGardenTests: XCTestCase {
    @MainActor
    func testSettingsExposeBackupAndApplyTheLightingChoice() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = UUID().uuidString
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let model = GardenModel(file: GardenFile(url: folder.appendingPathComponent("garden.json")))
        let display = ProgressDisplayPreferences(defaults: defaults)
        let notifications = GardenNotifications(preferences: NotificationPreferences(defaults: defaults), center: nil)
        let settings = AppSettingsWindow(notifications: notifications, display: display, updates: AppUpdates(), model: model)
        defer { settings.close(); model.shutdown() }
        NSApp.activate()
        settings.makeKeyAndOrderFront(nil)
        try await Task.sleep(for: .milliseconds(300))
        let exports = try await settings.textLocations("导出备份")
        let imports = try await settings.textLocations("导入备份")
        XCTAssertFalse(exports.isEmpty)
        XCTAssertFalse(imports.isEmpty)
        let options = try await settings.textLocations("夜晚")
        // The explanatory text beneath the picker also says "夜晚".
        try settings.clickTestPoint(XCTUnwrap(options.max(by: { $0.y < $1.y })))
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(display.lighting, .night)
        XCTAssertEqual(ProgressDisplayPreferences(defaults: defaults).lighting, .night)
    }

    @MainActor
    func testUnlockBannerIncludesTheNewStyleAndCardGrade() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = NotificationPreferences(defaults: defaults)
        func banner(_ times: Int) -> String? {
            GardenNotificationMessage.make(for: [.plantMatured(.pothos)], preferences: prefs,
                                           growthCount: { _ in times })?.body
        }
        XCTAssertEqual(banner(2)?.contains("银斑垂藤"), true)
        XCTAssertEqual(banner(2)?.contains("流金"), true)
        XCTAssertEqual(banner(3)?.contains("解锁"), false)
        XCTAssertEqual(banner(4)?.contains("星辉"), true)
        prefs.plantMaturity = false
        XCTAssertNil(banner(4))
    }

    private func sampleGarden() -> Garden {
        var clock = GardenClock()
        let calendar = FocusDates.local
        for (i, species) in [Species.pothos, .pothos, .pothos, .pothos, .cactus].enumerated() {
            let date = calendar.date(byAdding: .day, value: -i, to: Date())!
            clock.select(species)
            clock.replant(species)
            clock.start(at: 0, date: date.addingTimeInterval(-GrowthConfig.cycle(species)))
            clock.finish(at: GrowthConfig.cycle(species), date: date)
        }
        clock.place(.pothos, in: .moon, variant: .fourth)
        return clock.garden
    }

    func testLocalLightingBoundaries() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        for (hour, minute, result) in [(5, 59, true), (6, 0, false), (18, 59, false), (19, 0, true)] {
            let date = calendar.date(from: DateComponents(year: 2026, month: 6, day: 30, hour: hour, minute: minute))!
            XCTAssertEqual(DesktopLighting.automatic.isNight(at: date, calendar: calendar), result)
            XCTAssertTrue(DesktopLighting.night.isNight(at: date, calendar: calendar))
            XCTAssertFalse(DesktopLighting.day.isNight(at: date, calendar: calendar))
        }
    }

    @MainActor
    func testBackupDuringFocusAndRestorePreservePriorProgress() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        let backup = folder.appendingPathComponent("copy.json")
        try file.save(sampleGarden())
        let model = GardenModel(file: file)
        defer { model.shutdown() }
        XCTAssertTrue(model.addDisplay(.cactus, variant: .original, in: .moon))
        model.primary()
        let active = try XCTUnwrap(model.garden.active?.id)
        try await Task.sleep(for: .milliseconds(120))
        try model.exportBackup(to: backup)
        XCTAssertTrue(model.clock.running)
        let snapshot = try GardenFile.readBackup(backup)
        XCTAssertEqual(snapshot.active?.id, active)
        XCTAssertGreaterThan(snapshot.active?.elapsed ?? 0, 0)
        XCTAssertEqual(snapshot.displays.count, 1)
        XCTAssertEqual(snapshot.variant(for: .pothos), .fourth)
        model.finish()
        model.select(.cactus)
        model.primary()
        let otherID = try XCTUnwrap(model.garden.active?.id)
        let archive = try XCTUnwrap(model.restoreBackup(snapshot))
        let old = try GardenFile.readBackup(archive)
        XCTAssertEqual(old.active?.id, otherID)
        XCTAssertEqual(old.history.last?.id, active)
        XCTAssertEqual(model.garden, snapshot)
        XCTAssertEqual(try file.load(), snapshot)
        XCTAssertFalse(model.clock.running)
        model.primary()
        XCTAssertEqual(model.garden.active?.id, active)
    }

    @MainActor
    func testDisplayWindowAndCabinetInteractionsPersistIndependently() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        try file.save(sampleGarden())
        let preferences = DesktopPreferences(defaults)
        preferences.progressDisplay.lighting = .day
        let model = GardenModel(file: file)
        let plant = PlantPanel(model: model, preferences: preferences)
        defer { plant.shutdown(); model.shutdown() }
        plant.cabinet.show()
        let window = try XCTUnwrap(plant.cabinet.window)

        func capture(_ window: NSWindow, name: String) async throws {
            guard let path = ProcessInfo.processInfo.environment["GROWTH_PREVIEWS"] else { return }
            try await Task.sleep(for: .milliseconds(260))
            let bitmap = NSBitmapImageRep(cgImage: try await window.ownWindowImage())
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: path).appendingPathComponent(name + ".png"))
        }
        func click(_ text: String) async throws {
            try await Task.sleep(for: .milliseconds(180))
            let labels = try await window.textLocations(text)
            try window.clickTestPoint(XCTUnwrap(labels.first, text))
        }
        try await capture(window, name: "cabinet")
        try await click("查看纪念卡")
        let card = try XCTUnwrap(plant.keepsakes.window)
        try await capture(card, name: "starlight")
        let first = try await card.ownWindowImage()
        try await Task.sleep(for: .milliseconds(380))
        let second = try await card.ownWindowImage()
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let pixels = NSBitmapImageRep(cgImage: first).representation(using: .png, properties: [:])
            XCTAssertNotEqual(pixels, NSBitmapImageRep(cgImage: second).representation(using: .png, properties: [:]))
        }
        card.performClose(nil)
        try await click("成长回放")
        let replay = try XCTUnwrap(plant.cabinet.replay.window)
        XCTAssertTrue(replay.isVisible)
        plant.cabinet.replay.close()
        try await click("加为展示盆")
        try await Task.sleep(for: .milliseconds(180))
        let item = try XCTUnwrap(model.garden.displays.first)
        let extra = try XCTUnwrap(plant.displayWindows[item.id])
        XCTAssertEqual(item.variant, .fourth)
        XCTAssertTrue(extra.panel.isVisible)
        XCTAssertFalse(extra.panel.isOpaque)
        XCTAssertFalse(extra.panel.hasShadow)
        XCTAssertNotEqual(extra.panel.frame.origin, plant.panel.frame.origin)
        XCTAssertFalse(extra.surface.ink(at: .zero))
        let cast = try XCTUnwrap(extra.surface.subviews.compactMap { $0 as? NSHostingView<PlantCanvas> }.first)
        let primary = try XCTUnwrap(plant.surface.subviews.compactMap { $0 as? NSHostingView<PlantCanvas> }.first)
        XCTAssertFalse(cast.rootView.drawing.night)
        preferences.progressDisplay.lighting = .night
        XCTAssertTrue(cast.rootView.drawing.night)
        XCTAssertTrue(primary.rootView.drawing.night)
        XCTAssertEqual(DesktopPreferences(defaults).progressDisplay.lighting, .night)
        window.performClose(nil)

        model.replant()
        model.primary()
        let id = model.garden.active?.id
        let originalMain = plant.panel.frame
        let from = extra.surface.convert(CGPoint(x: 120, y: 220), to: nil)
        let to = CGPoint(x: from.x + 35, y: from.y + 66)
        for (type, point) in [(NSEvent.EventType.leftMouseDown, from), (.leftMouseDragged, to), (.leftMouseUp, from)] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: extra.panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            extra.panel.sendEvent(event)
        }
        XCTAssertNotEqual(item.origin, extra.panel.frame.origin)
        XCTAssertEqual(try file.load().displays.first?.origin, extra.panel.frame.origin)
        XCTAssertEqual(plant.panel.frame, originalMain)
        preferences.scaleSettings.setPercent(115)
        XCTAssertEqual(extra.panel.frame.size, plant.panel.frame.size)
        plant.toggleVisibility()
        XCTAssertFalse(extra.panel.isVisible)
        plant.toggleVisibility()
        XCTAssertTrue(extra.panel.isVisible)
        XCTAssertEqual(model.garden.active?.id, id)
        XCTAssertTrue(model.clock.running)
        XCTAssertLessThan(model.garden.progress(of: .pothos), 0.1)
        let calendar = FocusCalendarWindowController(model: model)
        calendar.show()
        try await capture(XCTUnwrap(calendar.window), name: "calendar")
        calendar.close()
        model.shutdown()
        let savedPosition = extra.panel.frame.origin
        plant.shutdown()
        let restored = GardenModel(file: file)
        let newDesktop = PlantPanel(model: restored, preferences: DesktopPreferences(defaults))
        defer { newDesktop.shutdown(); restored.shutdown() }
        XCTAssertEqual(newDesktop.displayWindows[item.id]?.panel.frame.origin, savedPosition)
        XCTAssertFalse(restored.clock.running)
        restored.removeDisplay(item.id)
        XCTAssertTrue(newDesktop.displayWindows.isEmpty)
        XCTAssertTrue(try file.load().displays.isEmpty)
    }
}
