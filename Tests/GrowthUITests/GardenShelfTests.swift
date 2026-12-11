import AppKit
import GrowthCore
import SwiftUI
import XCTest
@testable import GrowthUI

final class GardenShelfTests: XCTestCase {
    func testShelfFitsNarrowAndOffsetDesktopsAtAnyZoom() {
        for desktop in [CGRect(x: -1024, y: -80, width: 1010, height: 640),
                        CGRect(x: 0, y: 30, width: 1680, height: 1015)] {
            for count in [1,2,5,9,27,353] {
                for zoom in [50,100,200] {
                    let layout = ShelfLayout(count: count, percent: zoom, origin: CGPoint(x: 5000,y: -3000), desktop: desktop)
                    XCTAssertTrue(desktop.contains(layout.frame))
                    XCTAssertEqual(layout.pots.count, count)
                    for pot in layout.pots {
                        XCTAssertTrue(desktop.contains(pot))
                        XCTAssertTrue(layout.boards.contains { $0.maxY == pot.minY + (pot.height * 14 / 264).rounded() && $0.minX <= pot.minX && $0.maxX >= pot.maxX })
                    }
                    for board in layout.boards { XCTAssertTrue(desktop.contains(board)) }
                }
            }
        }
    }

    func testAvoidanceRequiresDwellAndResetsOnLeavingOrChangingModes() {
        var state = PointerAvoidance()
        XCTAssertFalse(state.update(mode: .avoid, overInk: true, now: 0))
        XCTAssertFalse(state.update(mode: .avoid, overInk: true, now: 0.6))
        XCTAssertTrue(state.update(mode: .avoid, overInk: true, now: 0.7))
        XCTAssertFalse(state.update(mode: .avoid, overInk: false, now: 0.72))
        XCTAssertFalse(state.faded)
        XCTAssertFalse(state.update(mode: .avoid, overInk: true, now: 5))
        XCTAssertTrue(state.update(mode: .passThrough, overInk: true, now: 6))
        XCTAssertFalse(state.faded)
        XCTAssertFalse(state.update(mode: .normal, overInk: true, now: 7))
    }

    @MainActor
    func testShelfArtworkIsDistinctAndExportsOptionalReference() throws {
        var images = Set<Data>()
        let styles = ShelfStyle.allCases.filter { $0 != .none }
        for style in styles {
            let shelf = PixelShelf(style: style, count: 3).frame(width: 720, height: 36)
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: shelf).cgImage))
            XCTAssertEqual(bitmap.colorAt(x: 0, y: 0)?.alphaComponent, 0)
            images.insert(try XCTUnwrap(bitmap.representation(using: .png, properties: [:])))
        }
        XCTAssertEqual(images.count, 4)
        guard let dir = ProcessInfo.processInfo.environment["GROWTH_PREVIEWS"] else { return }
        let art = VStack(spacing: 18) {
            ForEach(Array(styles.enumerated()), id: \.offset) { index, style in
                VStack(spacing: -10.5) {
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { n in
                            let species = Species.allCases[(index*3+n) % Species.allCases.count]
                            let pot = Planter.allCases[(index*3+n) % Planter.allCases.count]
                            let drawing = BotanicalDrawing(species, progress: 1, planter: pot, variant: .mutation)
                            PlantCanvas(drawing: drawing).frame(width: 180, height: 198)
                        }
                    }
                    PixelShelf(style: style, count: 3).frame(width: 540, height: 27).zIndex(-1)
                }
            }
        }.padding(18).background(Color(red: 0.95, green: 0.95, blue: 0.9))
        let renderer = ImageRenderer(content: art)
        renderer.scale = 2
        let image = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("shelves.png"))
    }

    @MainActor
    func testSampleReportAndEffectPreviews() throws {
        guard let output = ProcessInfo.processInfo.environment["GROWTH_PREVIEWS"] else { return }
        let dir = URL(fileURLWithPath: output)
        let start = try XCTUnwrap(FocusDates.local.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9)))
        var clock = GardenClock()
        for (index, length) in [65,32,91,44,116,53,19].enumerated() {
            let date = start.addingTimeInterval(Double(index * 86400))
            let duration = Double(length * 60)
            if index == 1 { clock.select(.cactus) }
            if index == 4 { clock.select(.sunflower) }
            clock.start(at: 0, date: date)
            clock.finish(at: duration, date: date.addingTimeInterval(duration))
        }
        clock.meet(.cat, at: start)
        let report = FocusReport(garden: clock.garden, period: .week, date: start)
        try FocusReportPoster(report: report).exportPNG(to: dir.appendingPathComponent("report.png"))
        let items: [GardenEffect] = [.visitor(.cat),.secret(.satellite),.planter(.koi)]
        let preview = HStack(spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                ZStack {
                    PlantCanvas(drawing: BotanicalDrawing([Species.pothos,.moonDig,.tulip][i], progress: 1,
                                                          planter: [Planter.porcelain,.moon,.koi][i]))
                    GardenEffectFrame(effect: items[i], progress: 1, phase: 0.55)
                }.frame(width: 240, height: 264)
            }
        }.padding(16).background(Color(red: 0.95, green: 0.95, blue: 0.9))
        let renderer = ImageRenderer(content: preview)
        renderer.scale = 2
        let image = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        try image.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("encounters.png"))
    }

    @MainActor
    func testGroupingDragLocksAndRestoresLoosePositions() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1")
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var clock = GardenClock()
        clock.start(at: 0)
        clock.finish(at: 3600)
        XCTAssertTrue(clock.addDisplay(.pothos, variant: .original, in: .porcelain))
        let id = try XCTUnwrap(clock.garden.displays.first?.id)
        let desktop = try XCTUnwrap(NSScreen.main?.visibleFrame)
        clock.moveDisplay(id, to: CGPoint(x: desktop.minX+310, y: desktop.minY+80))
        try file.save(clock.garden)
        let model = GardenModel(file: file)
        let prefs = DesktopPreferences(defaults)
        prefs.origin = CGPoint(x: desktop.minX+50, y: desktop.minY+80)
        let plant = PlantPanel(model: model, preferences: prefs)
        defer { plant.shutdown(); model.shutdown() }
        let extra = try XCTUnwrap(plant.displayWindows[id])
        let before = [plant.panel.frame, extra.panel.frame]
        let display = prefs.progressDisplay
        display.shelf = .wood
        let board = try XCTUnwrap(plant.boards.first)
        XCTAssertTrue(board.panel.isVisible)
        XCTAssertFalse(board.panel.hasShadow)
        XCTAssertEqual(plant.panel.frame.minY + 14, board.panel.frame.maxY)
        XCTAssertEqual(plant.panel.frame.maxX, extra.panel.frame.minX)
        func drag() throws {
            let start = plant.surface.convert(CGPoint(x: 120,y: 219), to: nil)
            let next = CGPoint(x: start.x+21, y: start.y+36)
            for (type, point) in [(NSEvent.EventType.leftMouseDown,start),(.leftMouseDragged,next),(.leftMouseUp,start)] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: plant.panel.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                plant.panel.sendEvent(event)
            }
        }
        let first = board.panel.frame
        try drag()
        XCTAssertEqual(first.offsetBy(dx: 21,dy: 36), board.panel.frame)
        XCTAssertEqual(board.panel.frame.minX, plant.panel.frame.minX)
        XCTAssertEqual(plant.panel.frame.maxX, extra.panel.frame.minX)
        display.locked = true
        let locked = board.panel.frame
        try drag()
        XCTAssertEqual(locked, board.panel.frame)
        display.interaction = .passThrough
        plant.refreshHitTesting(at: CGPoint(x: plant.panel.frame.midX, y: plant.panel.frame.minY+42))
        XCTAssertTrue(plant.panel.ignoresMouseEvents)
        XCTAssertTrue(extra.panel.ignoresMouseEvents)
        XCTAssertEqual(DesktopPreferences(defaults).progressDisplay.shelfOrigin, locked.origin)
        prefs.scaleSettings.setPercent(200)
        XCTAssertTrue(desktop.contains(plant.panel.frame))
        XCTAssertTrue(desktop.contains(extra.panel.frame))
        prefs.scaleSettings.setPercent(100)
        display.shelf = .none
        XCTAssertTrue(plant.boards.isEmpty)
        XCTAssertEqual(before, [plant.panel.frame, extra.panel.frame])
        plant.inviteVisitor()
        XCTAssertEqual(GardenVisitor.allCases.filter { model.garden.date(for: $0) != nil }.count, 1)
        display.visitors = false
        XCTAssertNil(plant.surface.playing)
        XCTAssertNil(extra.surface.playing)
        plant.toggleVisibility()
        display.visitors = true
        plant.inviteVisitor()
        XCTAssertEqual(GardenVisitor.allCases.filter { model.garden.date(for: $0) != nil }.count, 1)
        XCTAssertEqual(model.garden, try file.load())
    }

    @MainActor
    func testDwellMakesTheRealPanelTransparentAndClickableThrough() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1")
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = DesktopPreferences(defaults)
        prefs.progressDisplay.interaction = .avoid
        let pot = DesktopPotWindow(species: .pothos, variant: .original, planter: .terracotta, progress: 1,
                                   preferences: prefs, night: false, isPrimary: true)
        pot.restorePosition(nil)
        pot.panel.orderFrontRegardless()
        defer { pot.panel.orderOut(nil) }
        let cursor = pot.panel.convertPoint(toScreen: pot.surface.convert(pt(120,220), to: nil))
        pot.samplePointer(cursor)
        XCTAssertFalse(pot.panel.ignoresMouseEvents)
        try await Task.sleep(for: .milliseconds(680))
        for _ in 0..<10 { pot.samplePointer(cursor) }
        XCTAssertLessThan(pot.panel.alphaValue, 0.2)
        XCTAssertTrue(pot.panel.ignoresMouseEvents)
        for _ in 0..<10 { pot.samplePointer(pot.panel.frame.origin) }
        XCTAssertEqual(pot.panel.alphaValue, 1, accuracy: 0.01)
        pot.samplePointer(cursor)
        XCTAssertFalse(pot.panel.ignoresMouseEvents)
    }

    @MainActor
    func testGrowthAndSecretEffectsFollowVisiblePotsAndPause() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1")
        NSApplication.shared.setActivationPolicy(.accessory)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var clock = GardenClock()
        clock.start(at: 0); clock.finish(at: 3600)
        clock.replant(.pothos)
        clock.start(at: 0); clock.finish(at: 36000)
        clock.select(.cactus)
        clock.selectPlanter(.moon)
        try file.save(clock.garden)
        let model = GardenModel(file: file)
        let prefs = DesktopPreferences(defaults)
        let plant = PlantPanel(model: model, preferences: prefs)
        defer { plant.shutdown(); model.shutdown() }
        model.primary()
        XCTAssertEqual(plant.surface.playing, .planter(.moon))
        model.primary()
        XCTAssertNil(plant.surface.playing)
        model.finish()
        XCTAssertTrue(model.place(.pothos, in: .lantern, variant: .second))
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertNotNil(try file.load().date(for: GardenSecret.lanterns))
        XCTAssertEqual(plant.surface.playing, .secret(.lanterns))
        prefs.progressDisplay.effects = false
        XCTAssertNil(plant.surface.playing)
        prefs.progressDisplay.effects = true
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(plant.surface.playing, .secret(.lanterns))
        plant.toggleVisibility()
        XCTAssertNil(plant.surface.playing)
    }
}
