import AppKit
import GrowthCore
import ScreenCaptureKit
import Vision
import XCTest
@testable import GrowthUI

final class ProgressDisplayTests: XCTestCase {
    @MainActor
    func testIndependentDisplayChoicesSurviveReopening() throws {
        let name = "GrowthDisplayPreferences." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = DesktopPreferences(defaults).progressDisplay
        XCTAssertTrue(settings.showBar)
        XCTAssertTrue(settings.showPercent)
        for bar in [false, true] {
            for percent in [false, true] {
                settings.showBar = bar
                settings.showPercent = percent
                let restored = ProgressDisplayPreferences(defaults: defaults)
                XCTAssertEqual(restored.showBar, bar)
                XCTAssertEqual(restored.showPercent, percent)
            }
        }
    }

    @MainActor
    func testProgressPixelsBelowPotStayCenteredAndClickThroughAtDifferentScales() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let name = "GrowthProgressPixels." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: folder)
        }
        let visible = try XCTUnwrap(NSScreen.main).visibleFrame
        let prefs = DesktopPreferences(defaults)
        prefs.origin = NSPoint(x: floor(visible.midX - 120), y: floor(visible.midY - 180))
        let model = GardenModel(file: GardenFile(url: folder.appendingPathComponent("garden.json")))
        let backingFrame = NSRect(x: visible.midX - 150, y: visible.midY - 245, width: 300, height: 150)
        let under = NSWindow(contentRect: backingFrame, styleMask: .borderless, backing: .buffered, defer: false)
        under.orderFrontRegardless()
        defer { under.orderOut(nil) }
        let floating = PlantPanel(model: model, preferences: prefs)
        defer { floating.shutdown(); model.shutdown() }
        let panel = floating.panel
        let cursor = try XCTUnwrap(CGEvent(source: nil)).location
        defer { CGWarpMouseCursorPosition(cursor) }
        let desktopTop = try XCTUnwrap(NSScreen.screens.first).frame.maxY

        func bottomPixels() async throws -> Set<Int> {
            // Sample only the strip below the physical pot, excluding its antialiased edge.
            let content = try await SCShareableContent.currentProcess
            let window = try XCTUnwrap(content.windows.first { $0.windowID == panel.windowNumber })
            let config = SCStreamConfiguration()
            config.width = Int(panel.frame.width.rounded())
            config.height = Int(panel.frame.height.rounded())
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            config.includeChildWindows = false
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
            let pixels = NSBitmapImageRep(cgImage: image)
            var ink = Set<Int>()
            for y in Int(ceil(floating.surface.potBounds.maxY))..<pixels.pixelsHigh {
                for x in 0..<pixels.pixelsWide where (pixels.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.25 {
                    ink.insert(y * pixels.pixelsWide + x)
                }
            }
            return ink
        }

        for scale in [100, 50, 200] {
            prefs.scaleSettings.setPercent(scale)
            let frame = panel.frame
            var masks = [Set<Int>]()
            let variants = scale == 100 ? [(false, false), (true, false), (false, true), (true, true)] : [(true, true)]
            for (bar, percent) in variants {
                prefs.progressDisplay.showBar = bar
                prefs.progressDisplay.showPercent = percent
                try await Task.sleep(nanoseconds: 100_000_000)
                XCTAssertEqual(panel.frame, frame)
                let ink = try await bottomPixels()
                XCTAssertEqual(ink.isEmpty, !(bar || percent))
                if !bar && !percent { XCTAssertNil(floating.surface.accessibilityValue()) }
                if let sample = ink.first {
                    let width = Int(frame.width.rounded())
                    let columns = ink.map { $0 % width }
                    let inkCenter = Double(try XCTUnwrap(columns.min()) + (try XCTUnwrap(columns.max())) + 1) / 2
                    // Combined layout reserves space for 100%, even while showing a single digit.
                    let centerTolerance = (bar && percent ? 5.0 : 1.5) * Double(scale) / 100 + 1
                    XCTAssertEqual(inkCenter, floating.surface.potBounds.midX, accuracy: centerTolerance)
                    if bar && percent {
                        let x = frame.minX + CGFloat(sample % width) + 0.5
                        let y = frame.maxY - CGFloat(sample / width) - 0.5
                        XCTAssertEqual(CGWarpMouseCursorPosition(CGPoint(x: x, y: desktopTop - y)), .success)
                        try await Task.sleep(nanoseconds: 120_000_000)
                        XCTAssertTrue(panel.ignoresMouseEvents)
                        XCTAssertEqual(NSWindow.windowNumber(at: NSPoint(x: x, y: y), belowWindowWithWindowNumber: 0),
                                       under.windowNumber)
                    }
                }
                masks.append(ink)
            }
            if scale == 100 { XCTAssertEqual(Set(masks).count, 4) }
        }
    }

    @MainActor
    func testCurrentPlantPercentAndLifetimeFocusInOpenTimerPanel() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let name = "GrowthProgressWindow." + UUID().uuidString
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
        fixture.start(at: 5000)
        fixture.pause(at: 8599.95)
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let plant = PlantPanel(model: model, preferences: DesktopPreferences(defaults))
        defer { plant.shutdown(); model.shutdown() }
        plant.toggleControls()
        try await Task.sleep(nanoseconds: 120_000_000)

        func checkProgress(_ value: String) {
            XCTAssertTrue((plant.surface.accessibilityValue() as? String)?.contains(value) == true)
        }
        func checkTotal() async throws {
            let content = try await SCShareableContent.currentProcess
            let window = try XCTUnwrap(content.windows.first { $0.windowID == plant.controls.windowNumber })
            let config = SCStreamConfiguration()
            config.width = 2 * Int(plant.controls.frame.width)
            config.height = 2 * Int(plant.controls.frame.height)
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLanguages = ["zh-Hans", "en-US"]
            textRequest.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: image).perform([textRequest])
            let text = (textRequest.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: " ").folding(options: .widthInsensitive, locale: nil)
            XCTAssertTrue(text.contains(clockText(model.clock.focusSeconds)), text)
        }
        checkProgress("49%")
        XCTAssertEqual(clockText(model.clock.focusSeconds), "01:59:59")
        try await checkTotal()
        model.primary()
        try await Task.sleep(nanoseconds: 250_000_000)
        model.primary()
        try await Task.sleep(nanoseconds: 120_000_000)
        checkProgress("50%")
        try await checkTotal()
        let pausedFocus = model.clock.focusSeconds
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(model.clock.focusSeconds, pausedFocus)
        checkProgress("50%")
        model.finish()
        model.select(.pothos)
        try await Task.sleep(nanoseconds: 120_000_000)
        checkProgress("100%")
        try await checkTotal()
        model.select(.cactus)
        checkProgress("50%")
    }

}
