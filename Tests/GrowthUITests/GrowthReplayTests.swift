import AppKit
import GrowthCore
import ImageIO
import SwiftUI
import XCTest
@testable import GrowthUI

final class GrowthReplayTests: XCTestCase {
    @MainActor
    func testCancelSavePanelAndCloseReplayWhileFocusing() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = GardenModel(file: GardenFile(url: folder.appendingPathComponent("garden.json")))
        let controller = GrowthReplayWindowController()
        defer { controller.close(); model.shutdown() }
        model.primary()
        let session = try XCTUnwrap(model.garden.active?.id)
        let replay = GrowthReplay(species: .pothos, variant: .original, planter: .terracotta)
        controller.show(replay.species, variant: replay.variant, planter: replay.planter)
        let window = try XCTUnwrap(controller.window)
        XCTAssertTrue(window.isVisible)
        controller.save(replay)
        for _ in 0..<15 where window.attachedSheet == nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertNotNil(window.attachedSheet)
        let sheet = try XCTUnwrap(controller.savePanel)
        controller.save(replay)
        XCTAssertTrue(controller.savePanel === sheet)
        let before = try XCTUnwrap(model.garden.active?.elapsed)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertGreaterThan(try XCTUnwrap(model.garden.active?.elapsed), before)
        sheet.cancel(nil)
        for _ in 0..<15 where window.attachedSheet != nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertNil(window.attachedSheet)
        XCTAssertNil(controller.savePanel)
        XCTAssertNil(controller.fractionSaved)
        XCTAssertNil(controller.savedFileName)
        controller.close()
        XCTAssertNil(controller.window)
        controller.show(.sunflower, variant: .second, planter: .moon)
        XCTAssertEqual(controller.window?.title, "向日葵 · 成长回放")
        XCTAssertFalse(window.isVisible)
        XCTAssertTrue(model.clock.running)
        XCTAssertEqual(session, model.garden.active?.id)
    }

    func testFoilGradeFollowsMaturitiesAndCapsAtThree() {
        XCTAssertEqual(KeepsakeGrade(growthCount: 1), .dew)
        XCTAssertEqual(KeepsakeGrade(growthCount: 2), .gold)
        XCTAssertEqual(KeepsakeGrade(growthCount: 3), .gold)
        XCTAssertEqual(KeepsakeGrade(growthCount: 4), .starlight)
        XCTAssertEqual(KeepsakeGrade(growthCount: Int.max), .starlight)
    }

    @MainActor
    func testTransparentGIFReproducesEachGrowthStageWithoutTrails() async throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gif")
        defer { try? FileManager.default.removeItem(at: output) }
        let replay = GrowthReplay(species: .lastTram, variant: .fourth, planter: .aurora)
        var progress = [Double]()
        try await replay.export(to: output) { progress.append($0) }
        XCTAssertEqual(progress.count, GrowthReplay.frameCount)
        XCTAssertEqual(progress.last, 1)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetCount(source), GrowthReplay.frameCount)
        let last = GrowthReplay.frameCount - 1
        for index in [0, 20, 53, last] {
            let frame = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, index, nil))
            XCTAssertEqual(frame.width, 480)
            XCTAssertEqual(frame.height, 528)
            let bitmap = NSBitmapImageRep(cgImage: frame)
            XCTAssertEqual(bitmap.colorAt(x: 0, y: 0)?.alphaComponent, 0)
            XCTAssertEqual(bitmap.colorAt(x: 240, y: 444)?.alphaComponent, 1)

            let drawing = replay.drawing(at: Double(index) / Double(last))
            let renderer = ImageRenderer(content: PlantCanvas(drawing: drawing).frame(width: 240, height: 264))
            renderer.scale = 2
            let reference = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            var differences = 0
            for y in stride(from: 0, to: frame.height, by: 3) {
                for x in stride(from: 0, to: frame.width, by: 3) {
                    let visible = (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5
                    let expected = (reference.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5
                    if visible != expected { differences += 1 }
                }
            }
            XCTAssertEqual(differences, 0, "Frame \(index) must clear pixels left by the previous frame")
        }
    }

    func testCancelledExportPreservesExistingFile() async throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gif")
        let original = Data("previous".utf8)
        try original.write(to: output)
        defer { try? FileManager.default.removeItem(at: output) }
        let replay = GrowthReplay(species: .tulip, variant: .second, planter: .moon)
        let export = Task {
            try await replay.export(to: output) { _ in withUnsafeCurrentTask { $0?.cancel() } }
        }
        do {
            try await export.value
            XCTFail("The export should have been cancelled")
        } catch is CancellationError {}
        XCTAssertEqual(try Data(contentsOf: output), original)
    }
}
