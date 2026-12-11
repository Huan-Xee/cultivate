import XCTest
@testable import GrowthCore

final class GardenTests: XCTestCase {
    func testPlacingCabinetCombinationKeepsChangesAtomicAndSessionBound() {
        var clock = GardenClock()
        clock.start(at: 0)
        clock.advance(to: GrowthConfig.cycle(.pothos))
        let session = clock.garden.active
        let original = clock.garden
        XCTAssertFalse(clock.place(.cactus, in: .porcelain))
        XCTAssertEqual(clock.garden, original)
        XCTAssertTrue(clock.place(.pothos, in: .porcelain))
        XCTAssertEqual(clock.garden.active, session)
        XCTAssertTrue(clock.running)
        clock.pause(at: 3600)
        XCTAssertFalse(clock.place(.cactus, in: .terracotta))
        XCTAssertEqual(clock.garden.planter, .porcelain)
        clock.finish(at: 4000)
        let resting = clock.garden
        XCTAssertFalse(clock.place(.cactus, in: .horizon))
        XCTAssertFalse(clock.place(.moonDig, in: .terracotta))
        XCTAssertEqual(clock.garden, resting)
        XCTAssertTrue(clock.place(.cactus, in: .terracotta))
        XCTAssertEqual(clock.garden.selected, .cactus)
        XCTAssertEqual(clock.garden.progress(of: .cactus), 0)
        XCTAssertEqual(clock.garden.history.last?.plant, .pothos)
    }
    func testFractionalSessionAndPauses() {
        var clock = GardenClock()
        XCTAssertEqual(clock.garden.unlocked, [.pothos])
        clock.select(.sunflower)
        clock.start(at: 10)
        clock.advance(to: 10.25)
        clock.pause(at: 10.5)
        let half = clock.garden
        clock.advance(to: 500)
        XCTAssertEqual(clock.garden, half)
        clock.resume(at: 1000)
        clock.finish(at: 1000.125)
        clock.finish(at: 2000)
        XCTAssertEqual(clock.garden.history.count, 1)
        XCTAssertEqual(clock.garden.history.first?.elapsed, 0.625)
        XCTAssertEqual(clock.garden.growth[.pothos], 0.625)
    }

    func testSleepAndRepeatedNotifications() {
        var clock = GardenClock()
        clock.start(at: 1)
        clock.sleep(at: 3)
        clock.sleep(at: 4)
        clock.wake(at: 500)
        clock.wake(at: 501)
        clock.pause(at: 503)
        XCTAssertEqual(clock.garden.active?.elapsed, 5)
        clock.sleep(at: 504)
        clock.wake(at: 600)
        XCTAssertFalse(clock.running)
    }

    func testSequentialMaturityAndBinding() {
        var clock = GardenClock()
        var t = 0.0
        XCTAssertEqual(Species.allCases.map(GrowthConfig.cycle), [3600, 7200, 10800, 5400, 5400, 7200, 3600, 5400, 7200, 4500, 9000])
        for species in Species.allCases {
            clock.select(species)
            XCTAssertEqual(clock.garden.progress(of: species), 0)
            clock.start(at: t)
            t += GrowthConfig.cycle(species)
            clock.advance(to: t - 0.01)
            XCTAssertFalse(clock.garden.collection.contains(species))
            if let next = species.successor { XCTAssertFalse(clock.garden.unlocked.contains(next)) }
            clock.pause(at: t)
            XCTAssertEqual(clock.garden.progress(of: species), 1)
            XCTAssertTrue(clock.garden.collection.contains(species))
            if let next = species.successor {
                XCTAssertTrue(clock.garden.unlocked.contains(next))
                clock.select(next)
                XCTAssertEqual(clock.garden.progress(of: next), 0)
            }
            if species == .pothos { XCTAssertFalse(clock.garden.unlocked.contains(.sunflower)) }
            XCTAssertEqual(clock.garden.selected, species)
            clock.resume(at: t+2)
            clock.select(.pothos)
            XCTAssertEqual(clock.garden.active?.plant, species)
            clock.finish(at: t+3)
            XCTAssertEqual(clock.garden.history.last?.plant, species)
            XCTAssertEqual(clock.garden.history.last?.elapsed, GrowthConfig.cycle(species)+1)
            t += 20
        }
        clock.select(.pothos)
        XCTAssertEqual(clock.garden.progress(of: .pothos), 1)
        XCTAssertEqual(clock.garden.collection, Set(Species.allCases))
    }

    func testCollectedSunflowerUnlocksOnlyStrawberryOnUpgrade() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        try file.save(Garden())
        let old = #"{"version":1,"selected":"sunflower","unlocked":["pothos","cactus","sunflower"],"collection":["pothos","cactus","sunflower"],"growth":["pothos",3600,"cactus",7200,"sunflower",10801],"history":[]}"#
        try Data(old.utf8).write(to: file.url)
        let garden = try file.load()
        XCTAssertEqual(garden.selected, .sunflower)
        XCTAssertEqual(garden.unlocked, [.pothos, .cactus, .sunflower, .strawberry])
        XCTAssertEqual(garden.progress(of: .strawberry), 0)
        XCTAssertEqual(garden.collection, [.pothos, .cactus, .sunflower])
        XCTAssertEqual(garden.growth[.sunflower], 10801)
        try file.save(garden)
        XCTAssertEqual(try file.load(), garden)
    }

    func testTulipSaveUnlocksFirstDioramaAndPreservesAnExcavationCheckpoint() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let oldSave = #"{"version":1,"selected":"tulip","selectedPlanter":"porcelain","unlocked":["pothos","cactus","sunflower","strawberry","fern","pea","tulip"],"collection":["pothos","cactus","sunflower","strawberry","fern","pea","tulip"],"growth":["tulip",3601],"history":[]}"#
        try Data(oldSave.utf8).write(to: file.url)
        var clock = GardenClock(try file.load())
        XCTAssertEqual(clock.garden.selected, .tulip)
        XCTAssertEqual(clock.garden.planter, .porcelain)
        XCTAssertEqual(clock.garden.unlocked.subtracting(clock.garden.collection), [.lastTram])
        clock.select(.lastTram)
        clock.start(at: 0)
        clock.finish(at: GrowthConfig.cycle(.lastTram))
        XCTAssertEqual(clock.garden.growthCount(for: .lastTram), 1)
        clock.select(.moonDig)
        clock.start(at: 6000)
        clock.pause(at: 7800)
        try file.save(clock.garden)
        var resumed = GardenClock(try file.load())
        XCTAssertFalse(resumed.running)
        XCTAssertEqual(resumed.garden.progress(of: .moonDig), 0.25)
        XCTAssertFalse(resumed.garden.unlocked.contains(.lilyOfTheValley))
        resumed.resume(at: 100_000)
        resumed.finish(at: 105_400)
        XCTAssertEqual(resumed.garden.growthCount(for: .moonDig), 1)
        XCTAssertEqual(resumed.garden.active, nil)
        XCTAssertTrue(resumed.garden.unlocked.contains(.lilyOfTheValley))
        XCTAssertEqual(resumed.garden.progress(of: .lilyOfTheValley), 0)
    }

    func testLoadRecognizesMaturityUnderShorterCycle() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        try file.save(Garden())
        let oldSave = #"{"version":1,"selected":"pothos","unlocked":["pothos"],"collection":[],"growth":["pothos",3600.25],"history":[]}"#
        try Data(oldSave.utf8).write(to: file.url)
        let garden = try file.load()
        XCTAssertEqual(garden.growth[.pothos], 3600.25)
        XCTAssertEqual(garden.collection, [.pothos])
        XCTAssertEqual(garden.unlocked, [.pothos, .cactus])
        XCTAssertEqual(garden.progress(of: .cactus), 0)
        XCTAssertNil(garden.active)
    }

    func testRestoringCheckpointNeverStartsClock() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var clock = GardenClock(try file.load())
        clock.start(at: 0)
        clock.advance(to: 480.25)
        XCTAssertEqual(clock.garden.progress(of: .pothos), 480.25 / 3600, accuracy: 1e-9)
        try file.save(clock.garden)
        var restored = GardenClock(try file.load())
        XCTAssertFalse(restored.running)
        restored.advance(to: 86400)
        XCTAssertEqual(restored.garden, clock.garden)
        restored.resume(at: 86400)
        restored.finish(at: 86410)
        try file.save(restored.garden)
        XCTAssertEqual(try file.load().history.first?.elapsed, 490.25)
    }

    #if DEBUG
    func testAccelerationChangesGrowthCreditOnly() {
        var clock = GardenClock()
        clock.start(at: 0)
        clock.toggleAcceleration(at: 2)
        clock.toggleAcceleration(at: 12)
        clock.finish(at: 13)
        XCTAssertEqual(clock.garden.history[0].elapsed, 13)
        XCTAssertEqual(clock.garden.growth[.pothos], 3 + 10*GrowthConfig.acceleratedRate)
    }
    #endif

    func testPlantersUseLifetimeFocusAcrossCheckpointsAndSessions() throws {
        var clock = GardenClock()
        clock.selectPlanter(.moon)
        XCTAssertEqual(clock.garden.planter, .terracotta)
        clock.start(at: 0)
        #if DEBUG
        clock.toggleAcceleration(at: 0)
        #endif
        clock.sleep(at: 1799.5)
        XCTAssertFalse(clock.canUse(.porcelain))
        clock.wake(at: 9000)
        clock.pause(at: 9000.5)
        XCTAssertTrue(clock.canUse(.porcelain))
        XCTAssertFalse(clock.canUse(.moon))
        XCTAssertEqual(clock.garden.planter, .terracotta)
        let progress = clock.garden.growth
        clock.selectPlanter(.porcelain)
        XCTAssertEqual(clock.garden.growth, progress)
        XCTAssertEqual(clock.garden.active?.plant, .pothos)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        try file.save(clock.garden)
        clock = GardenClock(try file.load())
        XCTAssertFalse(clock.running)
        XCTAssertEqual(clock.garden.planter, .porcelain)
        XCTAssertEqual(clock.focusSeconds, 1800)
        clock.finish(at: 20000)
        clock.start(at: 30000)
        clock.advance(to: 35399.75)
        XCTAssertFalse(clock.canUse(.moon))
        clock.advance(to: 35400)
        XCTAssertEqual(clock.garden.planter, .porcelain)
        clock.selectPlanter(.moon)
        XCTAssertTrue(clock.running)
        XCTAssertEqual(clock.garden.planter, .moon)
        XCTAssertEqual(clock.focusSeconds, 7200)
        clock.finish(at: 35400)
        try file.save(clock.garden)
        XCTAssertEqual(GardenClock(try file.load()).focusSeconds, 7200)
        // Older files had the same session history but no cosmetic selection.
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file.url)) as? [String: Any])
        legacy.removeValue(forKey: "selectedPlanter")
        try JSONSerialization.data(withJSONObject: legacy).write(to: file.url)
        let upgraded = GardenClock(try file.load())
        XCTAssertTrue(upgraded.canUse(.moon))
        XCTAssertEqual(upgraded.garden.planter, .terracotta)
    }

    func testCountUpFormatting() {
        XCTAssertEqual(clockText(0), "00:00")
        XCTAssertEqual(clockText(59.9999), "00:59")
        XCTAssertEqual(clockText(3600), "01:00:00")
    }

    func testNewPlantersUseLegacyFocusAndPersistWithoutChangingTheSession() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        let legacy = #"""
        {"version":1,"selected":"pothos","selectedPlanter":"moon","unlocked":["pothos","cactus"],
         "collection":["pothos"],"growth":["pothos",14400],"history":[
           {"id":"4E347180-5CEB-4DF6-B783-5BB9F43C9A9C","plant":"pothos","elapsed":14400,"started":0,"finished":14400}
         ]}
        """#
        try Data(legacy.utf8).write(to: file.url)
        var clock = GardenClock(try file.load())
        XCTAssertEqual(Planter.allCases.map(\.unlockMinutes), [0, 30, 120, 240, 360, 600, 900, 1440])
        XCTAssertEqual(Planter.allCases.filter(clock.canUse), [.terracotta, .porcelain, .moon, .willow])
        XCTAssertEqual(clock.garden.planter, .moon)
        clock.selectPlanter(.willow)
        try file.save(clock.garden)
        XCTAssertEqual(try file.load().planter, .willow)

        clock.start(at: 14_400)
        let session = try XCTUnwrap(clock.garden.active?.id)
        for pot in [Planter.koi, .lantern, .aurora, .horizon] {
            let threshold = Double(pot.unlockMinutes * 60)
            XCTAssertEqual(clock.advance(to: threshold - 0.25), [])
            clock.selectPlanter(pot)
            XCTAssertNotEqual(clock.garden.planter, pot)
            XCTAssertEqual(clock.advance(to: threshold), [.planterUnlocked(pot)])
            clock.selectPlanter(pot)
            try file.save(clock.garden)
            let restored = GardenClock(try file.load())
            XCTAssertEqual(restored.garden.planter, pot)
            XCTAssertEqual(restored.garden.active?.id, session)
            XCTAssertFalse(restored.running)
            XCTAssertEqual(clock.advance(to: threshold + 0.25), [])
        }
    }
}
