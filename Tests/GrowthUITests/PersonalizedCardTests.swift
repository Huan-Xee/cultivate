import AppKit
import GrowthCore
import ImageIO
import SwiftUI
import XCTest
@testable import GrowthUI

final class PersonalizedCardTests: XCTestCase {
    @MainActor
    func testEditingAndTurningTheCardInItsWindow() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var fixture = GardenClock()
        let start = Date(timeIntervalSince1970: 1_791_234_000)
        fixture.start(at: 0, date: start)
        fixture.finish(at: 3600, date: start.addingTimeInterval(3600))
        fixture.replant(.pothos)
        fixture.start(at: 3600, date: start.addingTimeInterval(3600))
        fixture.finish(at: 7200, date: start.addingTimeInterval(7200))
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let cards = PlantKeepsakeWindowController(model: model)
        cards.show(.pothos, variant: .second, planter: .porcelain)
        let window = try XCTUnwrap(cards.window)
        defer { window.close(); model.shutdown() }
        window.appearance = NSAppearance(named: .aqua)
        let host = try XCTUnwrap(window.contentView as? NSHostingView<PlantKeepsakeCard>)
        let original = host.rootView.keepsake
        func capture(_ name: String) async throws {
            guard let path = ProcessInfo.processInfo.environment["GROWTH_PREVIEWS"] else { return }
            let bitmap = NSBitmapImageRep(cgImage: try await window.ownWindowImage())
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: path).appendingPathComponent(name + ".png"))
        }
        func tapHeader(_ indexFromRight: Int) async throws {
            let rightButton = window.frame.width / 2 + 128
            try window.clickTestPoint(CGPoint(x: rightButton - CGFloat(indexFromRight * 27), y: window.frame.height - 52))
            try await Task.sleep(for: .milliseconds(320))
        }
        func type(_ text: String, below label: String) async throws {
            let matches = try await window.textLocations(label)
            let heading = try XCTUnwrap(matches.first, label)
            try window.clickTestPoint(CGPoint(x: window.frame.width / 2, y: heading.y - 29))
            try await Task.sleep(for: .milliseconds(100))
            let editor = try XCTUnwrap(window.firstResponder as? NSTextView, label)
            editor.selectAll(nil)
            editor.insertText(text, replacementRange: editor.selectedRange())
            try await Task.sleep(for: .milliseconds(100))
        }
        try await Task.sleep(for: .milliseconds(220))
        try await tapHeader(2)
        try await type("小满", below: "昵称")
        try await type("每一点专注，都在悄悄生长。", below: "寄语")
        let moon = try await window.textLocations("月夜")
        try window.clickTestPoint(XCTUnwrap(moon.first))
        try await Task.sleep(for: .milliseconds(160))
        try await capture("card-editor")
        let save = try await window.textLocations("保存")
        try window.clickTestPoint(XCTUnwrap(save.first))
        try await Task.sleep(for: .milliseconds(300))
        let expected = CardPersonalization(nickname: "小满", message: "每一点专注，都在悄悄生长。", back: .moon)
        XCTAssertEqual(host.rootView.details, expected)
        XCTAssertEqual(try file.load().cardDetails?[.pothos], expected)
        XCTAssertEqual(host.rootView.keepsake, original)
        try await capture("card-back")
        let message = try await window.textLocations("专注")
        XCTAssertFalse(message.isEmpty)
        try await tapHeader(3)
        try await capture("card-front")
        let count = try await window.textLocations("成长次数")
        XCTAssertFalse(count.isEmpty)
    }

    func testPersonalizationRoundTripRetainsFirstDateAndOldCards() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var clock = GardenClock()
        let caption = CardPersonalization(nickname: "  绿   宝  ", message: "今天\n又前进了一步", back: .moon)
        clock.customizeCard(.pothos, details: caption)
        XCTAssertNil(clock.garden.cardDetails?[.pothos])
        clock.start(at: 0)
        clock.finish(at: 3600)
        let first = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        try file.save(clock.garden)
        let legacy = try file.load()
        XCTAssertNil(legacy.cardDetails)
        XCTAssertEqual(first, legacy.keepsake(for: .pothos))
        clock.customizeCard(.pothos, details: caption)
        XCTAssertEqual(clock.garden.keepsake(for: .pothos), first)
        clock.replant(.pothos)
        clock.start(at: 0)
        clock.finish(at: 3600)
        try file.save(clock.garden)
        let restored = try GardenFile.readBackup(file.url)
        let details = try XCTUnwrap(restored.cardDetails?[.pothos])
        XCTAssertEqual(details.nickname, "绿 宝")
        XCTAssertEqual(details.message, "今天 又前进了一步")
        XCTAssertEqual(details.back, .moon)
        XCTAssertEqual(restored.keepsake(for: .pothos)?.maturedAt, first.maturedAt)
        XCTAssertEqual(restored.growthCount(for: .pothos), 2)
        XCTAssertEqual(try JSONDecoder().decode(CardPersonalization.self, from: Data("{}".utf8)), CardPersonalization())
    }

    @MainActor
    func testExportIncludesBothSidesWithoutWindowControls() async throws {
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".gif")
        defer { try? FileManager.default.removeItem(at: target) }
        var clock = GardenClock()
        for _ in 0..<4 {
            clock.replant(.pothos)
            clock.start(at: 0)
            clock.finish(at: 3600)
        }
        let keepsake = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        let details = CardPersonalization(nickname: "星河", message: "写给刚刚发芽的自己", back: .sunset)
        for reduced in [false, true] {
            let card = KeepsakeGIF(keepsake: keepsake, variant: .fourth, planter: .horizon,
                                   details: details, dark: false, reducedMotion: reduced)
            try await card.export(to: target) { _ in }
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(target as CFURL, nil))
            XCTAssertEqual(CGImageSourceGetCount(source), reduced ? 2 : 36)
            func frame(_ index: Int) throws -> NSBitmapImageRep {
                let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, index, nil))
                XCTAssertEqual(image.width, 1104)
                XCTAssertEqual(image.height, 1320)
                return NSBitmapImageRep(cgImage: image)
            }
            let front = try frame(0)
            let back = try frame(reduced ? 1 : 30)
            XCTAssertEqual(front.colorAt(x: 8, y: 8)?.alphaComponent, 0)
            XCTAssertEqual(back.colorAt(x: 552, y: 546)?.alphaComponent, 1)
            XCTAssertNotEqual(front.colorAt(x: 552, y: 546), back.colorAt(x: 552, y: 546))
            if !reduced {
                let edge = try frame(21)
                XCTAssertEqual(edge.colorAt(x: 160, y: 540)?.alphaComponent, 0)
                XCTAssertEqual(front.colorAt(x: 160, y: 540)?.alphaComponent, 1)
            }
        }
    }
}
