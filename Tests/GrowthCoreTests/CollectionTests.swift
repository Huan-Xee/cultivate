import XCTest
import GrowthCore

final class CollectionTests: XCTestCase {
    func testReplantThresholdsForEverySpeciesAndExistingArchives() throws {
        var clock = GardenClock()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        for species in Species.allCases {
            clock.select(species)
            XCTAssertFalse(clock.addDisplay(species, variant: .original, in: .terracotta))
            for count in 1...4 {
                if count > 1 { clock.replant(species) }
                clock.start(at: 0)
                let cycle = GrowthConfig.cycle(species)
                clock.pause(at: cycle - 0.25)
                XCTAssertEqual(clock.garden.growthCount(for: species), count - 1)
                XCTAssertFalse(clock.place(species, in: .terracotta, variant: .fourth))
                clock.resume(at: cycle)
                clock.finish(at: cycle + 0.25)
                XCTAssertEqual(clock.garden.growthCount(for: species), count)
                XCTAssertEqual(clock.garden.canUse(.second, for: species), count >= 2)
                XCTAssertEqual(clock.garden.canUse(.fourth, for: species), count >= 4)
                // An old save has counts but no variant field. Unlocks must still be derived from it.
                try file.save(clock.garden)
                var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
                raw["selectedVariants"] = nil
                try JSONSerialization.data(withJSONObject: raw).write(to: file.url)
                let older = try GardenFile.readBackup(file.url)
                XCTAssertEqual(older.variant(for: species), .original)
                XCTAssertEqual(older.canUse(.second, for: species), count >= 2)
                XCTAssertEqual(older.canUse(.fourth, for: species), count == 4)
            }
            XCTAssertTrue(clock.place(species, in: .terracotta, variant: .fourth))
        }
        try file.save(clock.garden)
        let restored = try GardenFile.readBackup(file.url)
        for plant in Species.allCases { XCTAssertEqual(restored.variant(for: plant), .fourth) }
    }

    func testSeparateDisplaysAndPromotingAPlantKeepOneTimer() throws {
        var clock = GardenClock()
        for plant in [Species.pothos, .cactus] {
            clock.select(plant)
            clock.start(at: 0)
            clock.finish(at: GrowthConfig.cycle(plant))
        }
        XCTAssertTrue(clock.addDisplay(.pothos, variant: .original, in: .moon))
        XCTAssertFalse(clock.addDisplay(.pothos, variant: .original, in: .moon))
        XCTAssertFalse(clock.addDisplay(.pothos, variant: .fourth, in: .moon))
        XCTAssertFalse(clock.addDisplay(.pothos, variant: .original, in: .horizon))
        let id = try XCTUnwrap(clock.garden.displays.first?.id)
        let origin = CGPoint(x: 332, y: 266)
        clock.moveDisplay(id, to: origin)
        clock.start(at: 0)
        XCTAssertFalse(clock.promoteDisplay(id))
        clock.pause(at: 0.75)
        XCTAssertFalse(clock.promoteDisplay(id))
        XCTAssertEqual(clock.garden.active?.plant, .cactus)
        XCTAssertEqual(clock.garden.growth[.pothos], GrowthConfig.cycle(.pothos))
        clock.finish(at: 8)
        XCTAssertTrue(clock.promoteDisplay(id))
        XCTAssertEqual(clock.garden.selected, .pothos)
        XCTAssertEqual(clock.garden.planter, .moon)
        XCTAssertEqual(clock.garden.displays.first?.species, .cactus)
        XCTAssertEqual(clock.garden.displays.first?.origin, origin)
        XCTAssertEqual(clock.garden.history.last?.elapsed, 0.75)
    }

    func testBadBackupCannotIntroduceUnavailableDisplaysOrCorruptDurations() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var clock = GardenClock()
        clock.start(at: 0)
        clock.finish(at: 3600)
        clock.addDisplay(.pothos, variant: .original, in: .porcelain)
        try file.save(clock.garden)
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        var displays = try XCTUnwrap(original["displaySpecimens"] as? [[String: Any]])
        var history = try XCTUnwrap(original["history"] as? [[String: Any]])
        func reject(_ key: String, _ value: Any) throws {
            var raw = original
            raw[key] = value
            try JSONSerialization.data(withJSONObject: raw).write(to: file.url)
            XCTAssertThrowsError(try GardenFile.readBackup(file.url))
        }
        try reject("version", 99)
        try reject("displaySpecimens", displays + displays)
        displays[0]["variant"] = "fourth"
        try reject("displaySpecimens", displays)
        history[0]["dailyFocus"] = ["2025-02-30": 1]
        try reject("history", history)
        history[0]["elapsed"] = -1
        try reject("history", history)
        try reject("selected", "tulip")
    }
}
