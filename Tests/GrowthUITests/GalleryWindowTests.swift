import AppKit
import GrowthCore
import SwiftUI
import XCTest
@testable import GrowthUI

final class GalleryWindowTests: XCTestCase {
    @MainActor
    func testAllMedalMotifsAreDistinct() throws {
        var drawings = Set<Data>()
        for medal in GardenMedal.allCases {
            let view = MedalIcon(medal: medal).frame(width: 100, height: 124)
            let image = try XCTUnwrap(ImageRenderer(content: view).cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            XCTAssertEqual(bitmap.colorAt(x: 0, y: 0)?.alphaComponent, 0)
            drawings.insert(try XCTUnwrap(bitmap.representation(using: .png, properties: [:])))
        }
        XCTAssertEqual(drawings.count, GardenMedal.allCases.count)
    }

    @MainActor
    func testGalleryPagesAndReplaysDoNotChangeTheGarden() async throws {
        guard #available(macOS 14.4, *) else { throw XCTSkip("Window capture requires macOS 14.4") }
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GROWTH_WINDOW_TESTS"] == "1", "Requires a Mac desktop")
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var fixture = GardenClock()
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        var elapsed = 0.0
        for species in Species.allCases {
            fixture.select(species)
            for round in 1...(species == .pothos ? PlantVariant.mutation.requiredMaturities : 1) {
                if round > 1 { fixture.replant(species) }
                fixture.start(at: elapsed, date: date.addingTimeInterval(elapsed))
                elapsed += GrowthConfig.cycle(species)
                fixture.finish(at: elapsed, date: date.addingTimeInterval(elapsed))
            }
            if species == .moonDig { break }
        }
        for visitor in [GardenVisitor.butterfly, .bee, .cat] {
            fixture.meet(visitor, at: date.addingTimeInterval(elapsed))
        }
        XCTAssertTrue(fixture.place(.moonDig, in: .moon, variant: .original))
        XCTAssertTrue(fixture.discover(.satellite, at: date.addingTimeInterval(elapsed)))
        try file.save(fixture.garden)
        let model = GardenModel(file: file)
        let original = model.garden
        let gallery = GalleryWindow(model: model)
        defer { gallery.close(); model.shutdown() }
        gallery.show()
        let window = try XCTUnwrap(gallery.window)
        let host = try XCTUnwrap(window.contentView)
        gallery.show()
        XCTAssertTrue(gallery.window === window)
        XCTAssertTrue(window.isVisible)
        window.setContentSize(NSSize(width: 800, height: 596))
        try await Task.sleep(for: .milliseconds(320))
        var tabs = Set<Data>()
        let preview = ProcessInfo.processInfo.environment["GROWTH_PREVIEWS"]
        for (index, tab) in ["visitors", "secrets", "medals", "mutations"].enumerated() {
            // The four equal-width tab buttons occupy the top 60 points of the content view.
            let x = host.bounds.width * (Double(index) + 0.5) / 4
            let y = host.isFlipped ? 29 : host.bounds.height - 29
            try window.clickTestPoint(host.convert(pt(x, y), to: nil))
            try await Task.sleep(for: .milliseconds(index < 2 ? 950 : 250))
            let image = try await window.ownWindowImage()
            let strip = try XCTUnwrap(image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: 170)))
            let navigation = NSBitmapImageRep(cgImage: strip)
            tabs.insert(try XCTUnwrap(navigation.representation(using: .png, properties: [:])))
            if let preview {
                let bitmap = NSBitmapImageRep(cgImage: image)
                let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try data.write(to: URL(fileURLWithPath: preview).appendingPathComponent("gallery-" + tab + ".png"))
            }
        }
        XCTAssertEqual(tabs.count, 4)
        XCTAssertEqual(model.garden, original)
        XCTAssertEqual(try file.load(), original)
        gallery.close()
        XCTAssertNil(gallery.window)
    }
}
