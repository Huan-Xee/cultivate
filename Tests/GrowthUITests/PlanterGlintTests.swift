import AppKit
import GrowthCore
import SwiftUI
import XCTest
@testable import GrowthUI

final class PlanterGlintTests: XCTestCase {
    func testEntryPlaysOnceAndRequiresLeavingBeforeReplay() throws {
        var hover = PlanterHover()
        for overPot in [false, true, true] {
            hover.updatePointer(overPot: overPot, planter: .terracotta, at: 0, reduceMotion: false)
            XCTAssertNil(hover.progress(at: 0))
        }
        for planter in Planter.allCases where planter != .terracotta {
            hover.reset(overPot: false)
            hover.updatePointer(overPot: true, planter: planter, at: 10, reduceMotion: false)
            XCTAssertEqual(hover.progress(at: 10), 0)
            let halfway = 10 + PlanterHover.duration(for: planter) / 2
            let progress = try XCTUnwrap(hover.progress(at: halfway))
            XCTAssertEqual(progress, 0.5, accuracy: 0.001)
            // Crossing the edge mid-animation must preserve the original timeline.
            hover.updatePointer(overPot: false, planter: planter, at: halfway, reduceMotion: false)
            hover.updatePointer(overPot: true, planter: planter, at: halfway, reduceMotion: false)
            XCTAssertEqual(hover.progress(at: halfway), progress)
            XCTAssertNil(hover.progress(at: 20))
            hover.updatePointer(overPot: true, planter: planter, at: 21, reduceMotion: false)
            XCTAssertNil(hover.progress(at: 21))
            hover.updatePointer(overPot: false, planter: planter, at: 22, reduceMotion: false)
            hover.updatePointer(overPot: true, planter: planter, at: 23, reduceMotion: false)
            XCTAssertEqual(hover.progress(at: 23), 0)
        }
    }

    func testResetAndReduceMotionCancelWithoutReplayingUnderThePointer() {
        var hover = PlanterHover()
        for planter in Planter.allCases {
            hover.reset(overPot: false)
            hover.updatePointer(overPot: true, planter: planter, at: 1, reduceMotion: true)
            XCTAssertNil(hover.progress(at: 1), planter.name)
        }
        hover.updatePointer(overPot: false, planter: .moon, at: 2, reduceMotion: false)
        hover.updatePointer(overPot: true, planter: .moon, at: 3, reduceMotion: false)
        XCTAssertNotNil(hover.progress(at: 3))
        hover.updatePointer(overPot: true, planter: .moon, at: 3.1, reduceMotion: true)
        XCTAssertNil(hover.progress(at: 3.1))
        hover.updatePointer(overPot: true, planter: .moon, at: 3.2, reduceMotion: false)
        XCTAssertNil(hover.progress(at: 3.2))
        hover.updatePointer(overPot: false, planter: .moon, at: 4, reduceMotion: false)
        hover.updatePointer(overPot: true, planter: .moon, at: 5, reduceMotion: false)
        XCTAssertNotNil(hover.progress(at: 5))
        hover.reset(overPot: true)
        hover.updatePointer(overPot: true, planter: .porcelain, at: 5.1, reduceMotion: false)
        XCTAssertNil(hover.progress(at: 5.1))
    }

    @MainActor
    func testHoverHitsTheGlazedSilhouetteAtDifferentScales() {
        let drawing = BotanicalDrawing(.pothos, progress: 1, planter: .moon)
        for factor: CGFloat in [0.5, 1.37, 2] {
            let size = BotanicalDrawing.size
            let surface = PlantSurface(drawing: drawing, size: CGSize(width: size.width * factor, height: size.height * factor))
            // Gilded lip, body, brass foot, gap between the feet, bare soil, empty margin.
            for (x, y, expected) in [(68, 205, true), (120, 230, true), (81, 247, true),
                                     (120, 247, false), (102, 198, false), (25, 210, false)] {
                XCTAssertEqual(surface.onGlazedPot(at: CGPoint(x: CGFloat(x) * factor, y: CGFloat(y) * factor)), expected)
            }
        }
    }

    @MainActor
    func testSinglePointerJumpFromTransparentAreaPlaysOneGlint() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Reduce Motion is enabled")
        NSApplication.shared.setActivationPolicy(.accessory)
        let name = "GrowthGlintWindowTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: folder)
        }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var fixture = GardenClock()
        fixture.start(at: 0)
        fixture.finish(at: Double(Planter.horizon.unlockMinutes * 60))
        fixture.selectPlanter(.moon)
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let prefs = DesktopPreferences(defaults)
        let visible = try XCTUnwrap(NSScreen.main).visibleFrame
        prefs.origin = CGPoint(x: floor(visible.midX - 120), y: floor(visible.midY - 132))
        let originalCursor = try XCTUnwrap(CGEvent(source: nil)).location
        defer { CGWarpMouseCursorPosition(originalCursor) }
        let plant = PlantPanel(model: model, preferences: prefs)
        defer { plant.shutdown(); model.shutdown() }
        let canvas = try XCTUnwrap(plant.surface.subviews.compactMap { $0 as? NSHostingView<PlantCanvas> }.first)
        let desktopTop = try XCTUnwrap(NSScreen.screens.first).frame.maxY
        func jump(to point: CGPoint) {
            let screen = plant.panel.convertPoint(toScreen: plant.surface.convert(point, to: nil))
            XCTAssertEqual(CGWarpMouseCursorPosition(CGPoint(x: screen.x, y: desktopTop - screen.y)), .success)
        }

        for planter in [Planter.moon, .horizon, .horizon] {
            jump(to: CGPoint(x: 10, y: 10))
            model.selectPlanter(planter)
            try await Task.sleep(for: .milliseconds(160))
            XCTAssertTrue(plant.panel.ignoresMouseEvents)
            XCTAssertNil(canvas.rootView.glint)
            jump(to: CGPoint(x: 120, y: 230))
            // No second mouse movement to wake up the now-interactive window.
            var visibleFrame: PlanterGlintFrame?
            for _ in 0..<40 {
                try await Task.sleep(for: .milliseconds(25))
                if let frame = canvas.rootView.glint, frame.progress > 0.20 {
                    visibleFrame = frame
                    break
                }
            }
            let screenPoint = plant.panel.convertPoint(toScreen: plant.surface.convert(CGPoint(x: 120, y: 230), to: nil))
            let frontmost = NSWindow.windowNumber(at: screenPoint, belowWindowWithWindowNumber: 0)
            XCTAssertEqual(visibleFrame?.planter, planter, "Expected pointer at \(screenPoint), actual \(NSEvent.mouseLocation), front \(frontmost), panel \(plant.panel.windowNumber), click-through \(plant.panel.ignoresMouseEvents)")
            try await Task.sleep(for: .seconds(PlanterHover.duration(for: planter) + 0.2))
            XCTAssertNil(canvas.rootView.glint)
        }
    }

    @MainActor
    func testGlintFramesRestoreArtworkAndKeepTransparentEdges() throws {
        var peakAreas = [Planter: Int]()
        for planter in Planter.allCases {
            let drawing = BotanicalDrawing(.pothos, progress: 0.75, planter: planter)
            let size = BotanicalDrawing.size
            func render(_ progress: Double?) throws -> NSBitmapImageRep {
                let glint = progress.map { PlanterGlintFrame(planter: planter, progress: $0) }
                let view = PlantCanvas(drawing: drawing, glint: glint).frame(width: size.width, height: size.height)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1
                return NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            }
            let original = try render(nil)
            var patterns = [Set<Int>]()
            for time in [0.0, 0.30, 0.50, 0.70, 1.0] {
                let frame = try render(time)
                var changes = Set<Int>()
                var outsidePot = 0
                for y in 0..<frame.pixelsHigh {
                    for x in 0..<frame.pixelsWide where original.colorAt(x: x, y: y) != frame.colorAt(x: x, y: y) {
                        changes.insert(y * frame.pixelsWide + x)
                        let point = CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)
                        if !drawing.onPot(point) { outsidePot += 1 }
                    }
                }
                XCTAssertEqual(outsidePot, 0, "\(planter) at \(time)")
                if planter == .terracotta || time == 0 || time == 1 {
                    XCTAssertTrue(changes.isEmpty, "\(planter) at \(time)")
                } else {
                    XCTAssertFalse(changes.isEmpty, "\(planter) at \(time)")
                    patterns.append(changes)
                }
            }
            if planter != .terracotta {
                XCTAssertFalse(patterns.first == patterns.last, "Expected light to travel across \(planter.name)")
                peakAreas[planter] = patterns.map(\.count).max()
            }
            if planter == .horizon {
                // The back passage is hidden by the core. The front passage crosses it.
                let core = CGRect(x: 115, y: 219, width: 10, height: 13)
                let foot = CGRect(x: 101, y: 248, width: 38, height: 3)
                func changed(_ rect: CGRect, at time: Double) throws -> Bool {
                    let frame = try render(time)
                    for y in Int(rect.minY)..<Int(rect.maxY) {
                        for x in Int(rect.minX)..<Int(rect.maxX) {
                            if frame.colorAt(x: x, y: y) != original.colorAt(x: x, y: y) { return true }
                        }
                    }
                    return false
                }
                XCTAssertFalse(try changed(core, at: 0.33))
                XCTAssertTrue(try changed(core, at: 0.64))
                XCTAssertFalse(try changed(foot, at: 0.33))
                XCTAssertTrue(try changed(foot, at: 0.84))
            }
        }
        XCTAssertGreaterThan(try XCTUnwrap(peakAreas[.moon]), try XCTUnwrap(peakAreas[.porcelain]))
    }
}
