import AppKit
import GrowthCore
import SwiftUI
import ScreenCaptureKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import GrowthUI

final class WindowTests: XCTestCase {
    @MainActor
    func testFloatingPanelOnWindowServer() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1",
                          "Set GROWTH_WINDOW_TESTS=1 in a logged-in Mac desktop session")
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let screen = try XCTUnwrap(NSScreen.main)
        let name = "GrowthWindowTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = DesktopPreferences(defaults)
        prefs.origin = NSPoint(x: floor(screen.visibleFrame.midX - 120), y: floor(screen.visibleFrame.midY - 132))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = GardenModel(file: GardenFile(url: folder.appendingPathComponent("garden.json")))
        let under = NSWindow(contentRect: NSRect(origin: try XCTUnwrap(prefs.origin), size: BotanicalDrawing.size),
                             styleMask: .borderless, backing: .buffered, defer: false)
        under.backgroundColor = .white
        under.orderFrontRegardless()
        defer { under.orderOut(nil) }
        let floating = PlantPanel(model: model, preferences: prefs)
        defer { floating.shutdown() }
        let panel = floating.panel
        XCTAssertTrue(panel.isVisible)
        XCTAssertFalse(floating.controls.isVisible)
        XCTAssertFalse(panel.isOpaque)
        XCTAssertFalse(panel.hasShadow)
        XCTAssertFalse(panel.styleMask.contains(.titled))
        XCTAssertEqual(panel.backgroundColor.alphaComponent, 0)
        XCTAssertEqual(panel.level, .floating)
        XCTAssertEqual(panel.frame.origin, prefs.origin)
        func screenPoint(_ p: NSPoint) -> NSPoint {
            panel.convertPoint(toScreen: floating.surface.convert(p, to: nil))
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        if #available(macOS 14.4, *) {
            let shareable = try await SCShareableContent.currentProcess
            let target = try XCTUnwrap(shareable.windows.first { $0.windowID == panel.windowNumber })
            let config = SCStreamConfiguration()
            config.width = 240
            config.height = 264
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: target), configuration: config)
            let bitmap = NSBitmapImageRep(cgImage: image)
            XCTAssertEqual(bitmap.colorAt(x: 2, y: 2)?.alphaComponent, 0)
            XCTAssertEqual(bitmap.colorAt(x: 120, y: 230)?.alphaComponent, 1)
            if let path = ProcessInfo.processInfo.environment["GROWTH_CAPTURE"] {
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
        }
        let edge = screenPoint(NSPoint(x: 8, y: 10))
        let originalCursor = try XCTUnwrap(CGEvent(source: nil)).location
        defer { CGWarpMouseCursorPosition(originalCursor) }
        let desktopTop = try XCTUnwrap(NSScreen.screens.first).frame.maxY
        func movePointer(to p: NSPoint) async throws {
            XCTAssertEqual(CGWarpMouseCursorPosition(CGPoint(x: p.x, y: desktopTop - p.y)), .success)
            try await Task.sleep(nanoseconds: 150_000_000)
        }
        try await movePointer(to: edge)
        XCTAssertTrue(panel.ignoresMouseEvents)
        XCTAssertEqual(NSWindow.windowNumber(at: edge, belowWindowWithWindowNumber: 0), under.windowNumber)
        let pot = screenPoint(NSPoint(x: 120, y: 230))
        try await movePointer(to: pot)
        XCTAssertFalse(panel.ignoresMouseEvents)
        XCTAssertEqual(NSWindow.windowNumber(at: pot, belowWindowWithWindowNumber: 0), panel.windowNumber)
        XCTAssertTrue(floating.surface.hitTest(floating.surface.superview!.convert(panel.convertPoint(fromScreen: pot), from: nil)) === floating.surface)
        func send(_ kind: NSEvent.EventType, _ screenLocation: NSPoint) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: kind, location: panel.convertPoint(fromScreen: screenLocation),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            panel.sendEvent(event)
        }
        try send(.leftMouseDown, pot)
        try send(.leftMouseUp, pot)
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertTrue(floating.controls.isVisible)
        floating.controls.dismiss()
        let origin = panel.frame.origin
        let destination = NSPoint(x: pot.x+28, y: pot.y-11)
        try send(.leftMouseDown, pot)
        try send(.leftMouseDragged, destination)
        try send(.leftMouseUp, destination)
        XCTAssertEqual(panel.frame.origin, NSPoint(x: origin.x+28, y: origin.y-11))
        XCTAssertEqual(prefs.origin, panel.frame.origin)
        let moved = panel.frame.origin
        panel.setFrameOrigin(origin)
        floating.restorePosition()
        XCTAssertEqual(panel.frame.origin, moved)
        prefs.pinned = false
        floating.applyLevel()
        XCTAssertEqual(panel.level, .normal)
        floating.toggleVisibility()
        XCTAssertFalse(panel.isVisible)
        floating.toggleVisibility()
        XCTAssertTrue(panel.isVisible)
    }

    @MainActor
    func testControlsKeepPotBaselineAndStayOnScreen() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let visible = try XCTUnwrap(NSScreen.main).visibleFrame
        let name = "GrowthPlacementTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: folder)
        }
        let model = GardenModel(file: GardenFile(url: folder.appendingPathComponent("garden.json")))
        let plant = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { plant.shutdown(); model.shutdown() }
        let panel = plant.controls
        func pot() -> NSRect {
            plant.panel.convertToScreen(plant.surface.convert(plant.surface.potBounds, to: nil))
        }
        func checkBaseline() throws {
            let scroll = try XCTUnwrap(panel.contentView?.subviews.compactMap { $0 as? NSScrollView }.first)
            let document = try XCTUnwrap(scroll.documentView)
            XCTAssertGreaterThanOrEqual(scroll.documentVisibleRect.height + 0.5, document.fittingSize.height)
            XCTAssertTrue(panel.isVisible)
            XCTAssertTrue(visible.contains(panel.frame))
            XCTAssertEqual(panel.frame.minY, pot().minY, accuracy: 0.5)
        }
        for left in [true, false] {
            let x = left ? visible.minX : visible.maxX - plant.panel.frame.width
            plant.panel.setFrameOrigin(NSPoint(x: x, y: visible.minY))
            plant.toggleControls()
            try await Task.sleep(nanoseconds: 150_000_000)
            try checkBaseline()
            if left { XCTAssertGreaterThan(panel.frame.minX, pot().maxX) }
            else { XCTAssertLessThan(panel.frame.maxX, pot().minX) }
            XCTAssertGreaterThan(panel.frame.height, 250)
            plant.toggleControls()
        }
        plant.toggleControls()
        let initialHeight = panel.frame.height
        model.primary()
        try await Task.sleep(nanoseconds: 200_000_000)
        try checkBaseline()
        XCTAssertGreaterThan(panel.frame.height, initialHeight)
        model.finish()
        try await Task.sleep(nanoseconds: 150_000_000)
        try checkBaseline()
        plant.panel.setFrameOrigin(NSPoint(x: visible.midX, y: visible.maxY - plant.panel.frame.height))
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertTrue(visible.contains(panel.frame))
        XCTAssertEqual(panel.frame.maxY, visible.maxY, accuracy: 0.5)
        panel.cancelOperation(nil)
        XCTAssertFalse(panel.isVisible)
    }

    @MainActor
    func testSwitchPotInRunningFloatingPanel() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let name = "GrowthPlanterTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: folder)
        }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var fixture = GardenClock()
        fixture.start(at: 0)
        let lastUnlock = try XCTUnwrap(Planter.allCases.map(\.unlockMinutes).max())
        fixture.finish(at: Double(lastUnlock * 60))
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let plant = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { plant.shutdown(); model.shutdown() }
        plant.toggleControls()
        model.primary()
        let session = try XCTUnwrap(model.garden.active?.id)
        let origin = plant.panel.frame.origin
        let shelf = plant.controls
        try await Task.sleep(for: .milliseconds(200))
        if let path = ProcessInfo.processInfo.environment["GROWTH_PREVIEWS"] {
            let bitmap = NSBitmapImageRep(cgImage: try await shelf.ownWindowImage())
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path).appendingPathComponent("controls.png"))
        }
        // Prefer the actual AppKit segment. Translucent backgrounds can change Vision's OCR results.
        func planterTab(_ view: NSView) -> CGPoint? {
            if let picker = view as? NSSegmentedControl, picker.segmentCount == 2,
               picker.label(forSegment: 1) == "我的花盆" {
                return picker.convert(CGPoint(x: picker.bounds.width * 0.75, y: picker.bounds.midY), to: nil)
            }
            for child in view.subviews {
                if let tab = planterTab(child) { return tab }
            }
            return nil
        }
        if let content = shelf.contentView, let tab = planterTab(content) {
            try shelf.clickTestPoint(tab)
        } else {
            let tabs = try await shelf.textLocations("我的花盆")
            try shelf.clickTestPoint(XCTUnwrap(tabs.first))
        }
        try await Task.sleep(for: .milliseconds(200))
        for pot in Array(Planter.allCases.dropFirst()) + [.terracotta] {
            let name = String(pot.name.prefix(2))
            let buttons = try await shelf.textLocations(name)
            try shelf.clickTestPoint(XCTUnwrap(buttons.first, "Visible tile for " + pot.name))
            try await Task.sleep(nanoseconds: 120_000_000)
            XCTAssertTrue(model.clock.running)
            XCTAssertEqual(model.garden.active?.id, session)
            XCTAssertEqual(try file.load().planter, pot)
            let edge = CGPoint(x: 64, y: 220)
            XCTAssertEqual(plant.surface.ink(at: edge), BotanicalDrawing(potOnly: pot).onPot(edge))
            XCTAssertEqual(plant.panel.frame.origin, origin)
            let bounds = plant.panel.convertToScreen(plant.surface.convert(plant.surface.potBounds, to: nil))
            XCTAssertEqual(plant.controls.frame.minY, bounds.minY, accuracy: 0.5)
        }
    }

    @MainActor
    func testContinuousPlantRasters() async throws {
        func raster(_ species: Species, _ progress: Double) throws -> NSBitmapImageRep {
            let view = PlantCanvas(drawing: BotanicalDrawing(species, progress: progress))
                .frame(width: 240, height: 264)
            return NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: view).cgImage))
        }
        func count(_ frame: NSBitmapImageRep) -> Int {
            (0..<frame.pixelsHigh).reduce(0) { sum, y in
                sum + (0..<frame.pixelsWide).filter { (frame.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.5 }.count
            }
        }
        for plant in Species.allCases {
            let frames = try [0.0, 0.10, 0.11, 0.85, 1.0].map { try raster(plant, $0) }
            for frame in frames {
                for (x,y) in [(1,1), (238,1), (1,262), (238,262)] {
                    XCTAssertEqual(frame.colorAt(x: x, y: y)?.alphaComponent, 0)
                }
                XCTAssertEqual(frame.colorAt(x: 120, y: 230), frames[0].colorAt(x: 120, y: 230))
            }
            if plant.isDiorama {
                // Excavating stone changes its interior; a train can move in front of a building.
                // Compare the picture itself for these two scenes, including neighboring progress values.
                let images = try frames.map { try XCTUnwrap($0.representation(using: .png, properties: [:])) }
                XCTAssertTrue(zip(images, images.dropFirst()).allSatisfy { $0 != $1 }, plant.name)
                XCTAssertEqual(images[1], try raster(plant, 0.10).representation(using: .png, properties: [:]))
            } else {
                let areas = frames.map(count)
                XCTAssertTrue(zip(areas, areas.dropFirst()).allSatisfy { $0 < $1 }, "\(plant): \(areas)")
            }
        }
    }

    @MainActor
    func testCompletedTrainLightsItsWindowsAgainOnResume() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Light pulse is disabled")
        let name = "GrowthTramWindow." + UUID().uuidString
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
            if species == .lastTram { break }
        }
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let plant = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { plant.shutdown(); model.shutdown() }
        let canvas = try XCTUnwrap(plant.surface.subviews.compactMap { $0 as? NSHostingView<PlantCanvas> }.first)
        func picture() throws -> Data {
            let view = canvas.rootView.frame(width: 240, height: 264)
            let raster = NSBitmapImageRep(cgImage: try XCTUnwrap(ImageRenderer(content: view).cgImage))
            return try XCTUnwrap(raster.representation(using: .png, properties: [:]))
        }
        let resting = try picture()
        model.primary()
        XCTAssertNotEqual(try picture(), resting)
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(try picture(), resting)
        model.primary()
        model.primary()
        XCTAssertNotEqual(try picture(), resting)
        XCTAssertEqual(model.garden.growthCount(for: .lastTram), 1)
    }

    @MainActor
    func testInterchangeablePixelLayers() throws {
        let viewport = BotanicalDrawing.planterViewport
        let plantViewport = CGRect(x: 0, y: 0, width: 240, height: 204)
        let export = ProcessInfo.processInfo.environment["GROWTH_PIXEL_EXPORT"].map { URL(fileURLWithPath: $0) }
        if let export {
            for folder in ["plants", "planters", "growth", "glints"] {
                try FileManager.default.createDirectory(at: export.appendingPathComponent(folder), withIntermediateDirectories: true)
            }
        }
        func render(_ drawing: BotanicalDrawing, in rect: CGRect) throws -> NSBitmapImageRep {
            let view = PlantCanvas(drawing: drawing, viewport: rect).frame(width: rect.width, height: rect.height)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            return NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        }
        func save(_ image: NSBitmapImageRep, _ url: URL) throws {
            try XCTUnwrap(image.representation(using: .png, properties: [:])).write(to: url)
        }
        for pot in Planter.allCases {
            let drawing = BotanicalDrawing(potOnly: pot)
            let potBitmap = try render(drawing, in: viewport)
            XCTAssertEqual(potBitmap.colorAt(x: 1, y: 1)?.alphaComponent, 0)
            XCTAssertTrue(drawing.onPot(CGPoint(x: 120, y: 230)))
            XCTAssertEqual(drawing.potBounds.maxY, 251)
            for plant in Species.allCases {
                let planted = BotanicalDrawing(plant, progress: 0.6, planter: pot)
                XCTAssertEqual(drawing.potBounds, planted.potBounds)
                XCTAssertTrue(planted.onPot(CGPoint(x: 120, y: 230)))
                XCTAssertFalse(planted.contains(CGPoint(x: 4, y: 4)))
            }
            if let export {
                try save(potBitmap, export.appendingPathComponent("planters/\(pot.rawValue).png"))
                if PlanterHover.duration(for: pot) > 0 {
                    try writeGlintPreview(of: pot, to: export.appendingPathComponent("glints/\(pot.rawValue).gif"))
                }
            }
        }
        for species in Species.allCases {
            let drawing = BotanicalDrawing(plantOnly: species, progress: 1)
            XCTAssertFalse(drawing.contains(CGPoint(x: 120, y: 230)))
            let bitmap = try render(drawing, in: plantViewport)
            XCTAssertEqual(bitmap.colorAt(x: 0, y: 0)?.alphaComponent, 0)
            if let export {
                try save(bitmap, export.appendingPathComponent("plants/\(species.rawValue).png"))
                try writeGrowthPreview(of: species, to: export.appendingPathComponent("growth/\(species.rawValue).gif"))
            }
        }
        if let export {
            let fern = BotanicalDrawing(.fern, progress: 1, planter: .horizon)
            let preview = try render(fern, in: CGRect(origin: .zero, size: BotanicalDrawing.size))
            try save(preview, export.appendingPathComponent("horizon-fern.png"))
        }
    }

    @MainActor
    private func writeGlintPreview(of pot: Planter, to url: URL) throws {
        let duration = PlanterHover.duration(for: pot)
        let steps = Int(ceil(duration * 25))
        let viewport = BotanicalDrawing.planterViewport
        let drawing = BotanicalDrawing(potOnly: pot)
        let gif = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, steps + 1, nil))
        for i in 0...steps {
            try autoreleasepool {
                let glint = PlanterGlintFrame(planter: pot, progress: Double(i) / Double(steps))
                let view = PlantCanvas(drawing: drawing, viewport: viewport, glint: glint)
                    .frame(width: viewport.width, height: viewport.height)
                    .background(Color(red: 0.97, green: 0.96, blue: 0.93))
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                let image = try XCTUnwrap(renderer.cgImage)
                let delay = i == 0 ? 0.45 : duration / Double(steps)
                CGImageDestinationAddImage(gif, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
            }
        }
        XCTAssertTrue(CGImageDestinationFinalize(gif))
    }

    @MainActor
    private func writeGrowthPreview(of plant: Species, to url: URL) throws {
        let last = 48
        let gif = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, last+1, nil))
        CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for i in 0...last {
            try autoreleasepool {
                let view = PlantCanvas(drawing: BotanicalDrawing(plant, progress: Double(i)/Double(last)))
                    .frame(width: 240, height: 264)
                    .background(Color(red: 0.97, green: 0.96, blue: 0.93))
                let image = try XCTUnwrap(ImageRenderer(content: view).cgImage)
                let delay = i == last ? 2.2 : (i == 0 ? 0.6 : 0.095)
                let properties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]]
                CGImageDestinationAddImage(gif, image, properties as CFDictionary)
            }
        }
        XCTAssertTrue(CGImageDestinationFinalize(gif))
    }

    @MainActor
    func testLiveTimerCheckpointsAndResumesFromDisk() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        let model = GardenModel(file: file)
        model.primary()
        try await Task.sleep(nanoseconds: 5_600_000_000)
        let checkpoint = try file.load()
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(checkpoint.active?.elapsed), 5)
        XCTAssertGreaterThan(checkpoint.progress(of: .pothos), 0)
        model.primary()
        let paused = model.garden
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(paused, model.garden)
        model.primary()
        try await Task.sleep(nanoseconds: 100_000_000)
        model.shutdown()
        let relaunched = GardenModel(file: file)
        XCTAssertEqual(model.garden, relaunched.garden)
        XCTAssertFalse(relaunched.clock.running)
        relaunched.primary()
        try await Task.sleep(nanoseconds: 100_000_000)
        relaunched.finish()
        let history = try file.load().history
        XCTAssertEqual(history.count, 1)
        XCTAssertGreaterThan(history[0].elapsed, try XCTUnwrap(paused.active?.elapsed))
    }
}
