import AppKit
import GrowthCore
import ScreenCaptureKit
import SwiftUI
import Vision
import XCTest
@testable import GrowthUI

final class KeepsakeWindowTests: XCTestCase {
    @MainActor
    func testOpeningCardsFromCollectionPreservesIdleRunningAndPausedPlant() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let name = "GrowthKeepsakeWindow." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: folder)
        }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var fixture = GardenClock()
        fixture.start(at: 0)
        fixture.finish(at: 3600)
        fixture.select(.cactus)
        fixture.start(at: 3600)
        fixture.finish(at: 10800)
        try file.save(fixture.garden)

        let model = GardenModel(file: file)
        let plant = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { plant.shutdown(); model.shutdown() }
        let shelf = plant.controls
        plant.keepsakes.show(.sunflower)
        XCTAssertNotEqual(plant.keepsakes.window?.isVisible, true)

        func clickInCollection(_ text: String, column: Int = 0) async throws {
            if !shelf.isVisible { plant.toggleControls() }
            try await Task.sleep(nanoseconds: 180_000_000)
            let points = try await shelf.textLocations(text)
            if text == "纪念卡" { XCTAssertEqual(points.count, 2, "Only mature plants offer a card") }
            let location = try XCTUnwrap(points.dropFirst(column).first)
            try shelf.clickTestPoint(location)
            try await Task.sleep(nanoseconds: 150_000_000)
        }

        try await clickInCollection("纪念卡")
        let card = try XCTUnwrap(plant.keepsakes.window)
        XCTAssertTrue(card.isVisible)
        XCTAssertFalse(shelf.isVisible)
        XCTAssertEqual(card.title, "绿萝 · 纪念卡")
        XCTAssertEqual(model.garden.selected, .cactus)
        XCTAssertNil(model.garden.active)
        plant.keepsakes.show(.cactus)
        XCTAssertTrue(plant.keepsakes.window === card)
        XCTAssertEqual(card.title, "仙人掌 · 纪念卡")
        let visibleCard = try XCTUnwrap(card.contentView as? NSHostingView<PlantKeepsakeCard>)
        XCTAssertEqual(visibleCard.rootView.keepsake.growthCount, 1)
        model.primary()
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(visibleCard.rootView.keepsake.growthCount, 1)
        model.finish()
        XCTAssertEqual(visibleCard.rootView.keepsake.growthCount, 1)
        card.performClose(nil)
        XCTAssertFalse(card.isVisible)

        try await clickInCollection("再种一盆")
        XCTAssertEqual(model.garden.progress(of: .cactus), 0)
        XCTAssertEqual(model.garden.growthCount(for: .cactus), 1)
        XCTAssertTrue(model.garden.collection.contains(.cactus))
        XCTAssertNil(model.garden.active)
        let restored = try file.load()
        XCTAssertEqual(restored.progress(of: .cactus), 0)
        XCTAssertEqual(restored.keepsake(for: .cactus)?.growthCount, 1)

        try await clickInCollection("向日葵")
        XCTAssertEqual(model.garden.selected, .sunflower)
        model.primary()
        let session = try XCTUnwrap(model.garden.active?.id)
        try await clickInCollection("纪念卡", column: 1)
        XCTAssertEqual(plant.keepsakes.window?.title, "仙人掌 · 纪念卡")
        XCTAssertTrue(model.clock.running)
        XCTAssertEqual(model.garden.active?.id, session)
        XCTAssertEqual(model.garden.active?.plant, .sunflower)
        plant.keepsakes.window?.performClose(nil)

        model.primary()
        let paused = try XCTUnwrap(model.garden.active)
        try await clickInCollection("纪念卡")
        XCTAssertEqual(plant.keepsakes.window?.title, "绿萝 · 纪念卡")
        XCTAssertFalse(model.clock.running)
        XCTAssertEqual(model.garden.active, paused)
        XCTAssertEqual(model.garden.selected, .sunflower)
    }

    @MainActor
    func testNewScenesAndFlowersCanBeSelectedAndOpenTheirOwnCards() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let name = "GrowthNewCollection." + UUID().uuidString
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name); try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var fixture = GardenClock()
        var time = 0.0
        for species in Species.allCases {
            fixture.select(species)
            fixture.start(at: time)
            time += GrowthConfig.cycle(species)
            fixture.finish(at: time)
        }
        fixture.select(.pothos)
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let plant = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { plant.shutdown(); model.shutdown() }
        let shelf = plant.controls
        for species in [Species.lastTram, .moonDig, .lilyOfTheValley, .nightBloom] {
            plant.toggleControls()
            let scroll = try XCTUnwrap(shelf.contentView?.subviews.compactMap { $0 as? NSScrollView }.first)
            let document = try XCTUnwrap(scroll.documentView)
            document.scrollToVisible(CGRect(x: 10, y: document.isFlipped ? document.bounds.maxY - 4 : 1, width: 4, height: 3))
            try await Task.sleep(for: .milliseconds(200))
            // Each tile has a unique prefix. Vision can confuse 末 and 未 at this caption size.
            let labels = try await shelf.textLocations(String(species.name.prefix(2)))
            let tile = try XCTUnwrap(labels.min(by: { $0.y < $1.y }), species.name)
            try shelf.clickTestPoint(tile)
            XCTAssertEqual(try file.load().selected, species)
            let cards = try await shelf.textLocations("纪念卡")
            let beneath = cards.filter { $0.y < tile.y && abs($0.x - tile.x) < 30 }
            try shelf.clickTestPoint(XCTUnwrap(beneath.max(by: { $0.y < $1.y })))
            let card = try XCTUnwrap(plant.keepsakes.window)
            XCTAssertEqual(card.title, species.name + " · 纪念卡")
            XCTAssertTrue(card.isVisible)
            card.performClose(nil)
        }
    }

    @MainActor
    func testOpenCardUpdatesWhenSecondSeedMatures() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        let cycle = GrowthConfig.cycle(.pothos)
        var fixture = GardenClock()
        fixture.start(at: 0)
        fixture.finish(at: cycle)
        fixture.replant(.pothos)
        fixture.start(at: cycle)
        fixture.pause(at: cycle * 2 - 0.05)
        try file.save(fixture.garden)

        let model = GardenModel(file: file)
        let cards = PlantKeepsakeWindowController(model: model)
        cards.show(.pothos)
        defer { cards.window?.close(); model.shutdown() }
        let view = try XCTUnwrap(cards.window?.contentView as? NSHostingView<PlantKeepsakeCard>)
        XCTAssertEqual(view.rootView.keepsake.growthCount, 1)
        let maturity = expectation(description: "second pothos reached maturity")
        model.onMilestones = { events in
            if events.contains(.plantMatured(.pothos)) { maturity.fulfill() }
        }
        model.primary()
        await fulfillment(of: [maturity], timeout: 3)
        XCTAssertEqual(view.rootView.keepsake.growthCount, 2)
        let saved = try file.load()
        XCTAssertEqual(saved.keepsake(for: .pothos), view.rootView.keepsake)
    }

}

@MainActor
extension NSWindow {
    func clickTestPoint(_ point: CGPoint) throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            sendEvent(event)
        }
    }

    // Read only this test process's panel. No system-wide accessibility or input privileges are needed.
    @available(macOS 14.4, *)
    func ownWindowImage() async throws -> CGImage {
        let windows = try await SCShareableContent.currentProcess.windows
        let target = try XCTUnwrap(windows.first { $0.windowID == self.windowNumber })
        let size = frame.size
        let config = SCStreamConfiguration()
        config.width = 2 * Int(size.width)
        config.height = 2 * Int(size.height)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        config.includeChildWindows = false
        return try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: target), configuration: config)
    }

    @available(macOS 14.4, *)
    func textLocations(_ text: String) async throws -> [CGPoint] {
        let image = try await ownWindowImage()
        let size = frame.size
        let recognition = VNRecognizeTextRequest()
        recognition.recognitionLanguages = ["zh-Hans", "en-US"]
        recognition.customWords = [text]
        try VNImageRequestHandler(cgImage: image).perform([recognition])
        var points: [CGPoint] = []
        for result in recognition.results ?? [] {
            guard let candidate = result.topCandidates(1).first else { continue }
            var suffix = candidate.string.startIndex..<candidate.string.endIndex
            while let match = candidate.string.range(of: text, range: suffix) {
                let box = try XCTUnwrap(try candidate.boundingBox(for: match)).boundingBox
                points.append(CGPoint(x: box.midX * size.width, y: box.midY * size.height))
                suffix = match.upperBound..<suffix.upperBound
            }
        }
        return points.sorted { $0.x < $1.x }
    }
}
