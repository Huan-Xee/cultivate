import XCTest
@testable import GrowthCore

final class KeepsakeTests: XCTestCase {
    func testCardDatesAndMaturitiesSurviveReload() throws {
        let started = Date(timeIntervalSinceReferenceDate: 250_000)
        let nextDay = started.addingTimeInterval(86_400)
        var clock = GardenClock()
        XCTAssertNil(clock.garden.keepsake(for: .pothos))

        clock.start(at: 0, date: started)
        clock.sleep(at: 3599, date: started.addingTimeInterval(3599))
        XCTAssertNil(clock.garden.keepsake(for: .pothos))
        clock.wake(at: 40_000)
        clock.pause(at: 40_003, date: nextDay.addingTimeInterval(3))
        let original = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        XCTAssertEqual(original.species, .pothos)
        XCTAssertEqual(original.firstPlantedAt, started)
        XCTAssertEqual(original.maturedAt, nextDay.addingTimeInterval(1))
        XCTAssertEqual(original.growthCount, 1)
        XCTAssertNil(clock.garden.keepsake(for: .cactus))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        try file.save(clock.garden)
        clock = GardenClock(try file.load())
        clock.resume(at: 50_000)
        clock.finish(at: 50_030, date: nextDay.addingTimeInterval(200))
        XCTAssertEqual(clock.garden.keepsake(for: .pothos), original)

        clock.start(at: 60_000, date: nextDay.addingTimeInterval(400))
        clock.finish(at: 60_000, date: nextDay.addingTimeInterval(400))
        XCTAssertEqual(clock.garden.keepsake(for: .pothos), original)
        clock.start(at: 80_000, date: nextDay.addingTimeInterval(600))
        clock.advance(to: 80_000.1, date: nextDay.addingTimeInterval(600.1))
        XCTAssertEqual(clock.garden.keepsake(for: .pothos)?.growthCount, 1)
        clock.finish(at: 80_001, date: nextDay.addingTimeInterval(601))
        clock.select(.cactus)
        clock.start(at: 90_000, date: nextDay.addingTimeInterval(1000))
        clock.finish(at: 99_000, date: nextDay.addingTimeInterval(10_000))
        XCTAssertEqual(clock.garden.keepsake(for: .cactus)?.growthCount, 1)
        XCTAssertEqual(clock.garden.keepsake(for: .cactus)?.maturedAt, nextDay.addingTimeInterval(8200))
        XCTAssertEqual(clock.garden.keepsake(for: .pothos)?.growthCount, 1)
        XCTAssertEqual(clock.garden.keepsake(for: .pothos)?.maturedAt, original.maturedAt)
        try file.save(clock.garden)
        XCTAssertEqual(try file.load(), clock.garden)
    }

    func testOldCollectionWithIncompleteHistoryKeepsOnlyKnownDates() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        let json = """
        {"version":1,"selected":"pothos","unlocked":["pothos","cactus"],"collection":["pothos","cactus"],
         "growth":["pothos",3600,"cactus",7200],"history":[
           {"id":"4E347180-5CEB-4DF6-B783-5BB9F43C9A9C","plant":"pothos","elapsed":3600,"started":200,"finished":190000}
         ]}
        """
        try Data(json.utf8).write(to: file.url)
        var clock = GardenClock(try file.load())
        let pothos = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        XCTAssertEqual(pothos.firstPlantedAt, Date(timeIntervalSinceReferenceDate: 200))
        XCTAssertNil(pothos.maturedAt)
        XCTAssertEqual(pothos.growthCount, 1)
        let cactus = try XCTUnwrap(clock.garden.keepsake(for: .cactus))
        XCTAssertNil(cactus.firstPlantedAt)
        XCTAssertNil(cactus.maturedAt)
        XCTAssertEqual(cactus.growthCount, 1)

        clock.select(.cactus)
        clock.start(at: 0)
        clock.finish(at: 5)
        try file.save(clock.garden)
        let later = try XCTUnwrap(file.load().keepsake(for: .cactus))
        XCTAssertNil(later.firstPlantedAt)
        XCTAssertNil(later.maturedAt)
        XCTAssertEqual(later.growthCount, 1)
    }

    func testOnlyFinishingAnExplicitlyReplantedSeedCreditsAnotherMaturity() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = GardenFile(url: dir.appendingPathComponent("garden.json"))
        var clock = GardenClock()
        let cycle = GrowthConfig.cycle(.pothos)
        let date = Date(timeIntervalSinceReferenceDate: 80_000)
        XCTAssertFalse(clock.garden.canReplant(.pothos))
        clock.start(at: 0, date: date)
        clock.finish(at: cycle * 3, date: date.addingTimeInterval(cycle * 3))
        let first = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        XCTAssertEqual(first.growthCount, 1)
        XCTAssertTrue(clock.garden.canReplant(.pothos))
        clock.select(.cactus)
        clock.replant(.pothos)
        XCTAssertEqual(clock.garden.selected, .pothos)
        XCTAssertEqual(clock.garden.progress(of: .pothos), 0)
        XCTAssertFalse(clock.garden.canReplant(.pothos))
        XCTAssertEqual(clock.garden.keepsake(for: .pothos), first)
        clock.start(at: 0)
        clock.pause(at: cycle / 2)
        clock.replant(.pothos)
        XCTAssertEqual(clock.garden.progress(of: .pothos), 0.5)
        try file.save(clock.garden)
        clock = GardenClock(try file.load())
        XCTAssertFalse(clock.running)
        XCTAssertEqual(clock.garden.progress(of: .pothos), 0.5)
        clock.finish(at: 8000)
        clock.select(.cactus)
        clock.select(.pothos)
        clock.replant(.pothos)
        XCTAssertEqual(clock.garden.progress(of: .pothos), 0.5)
        clock.start(at: 0)
        XCTAssertEqual(clock.advance(to: cycle / 2), [.plantMatured(.pothos), .planterUnlocked(.willow)])
        XCTAssertEqual(clock.garden.progress(of: .pothos), 1)
        XCTAssertFalse(clock.garden.canReplant(.pothos))
        clock.replant(.pothos)
        try file.save(clock.garden)
        clock = GardenClock(try file.load())
        XCTAssertEqual(clock.garden.growthCount(for: .pothos), 2)
        clock.resume(at: 0)
        XCTAssertEqual(clock.finish(at: cycle * 3), [.planterUnlocked(.koi)])
        let second = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        XCTAssertEqual(second.growthCount, 2)
        XCTAssertEqual(second.maturedAt, first.maturedAt)
        XCTAssertEqual(second.firstPlantedAt, first.firstPlantedAt)
        XCTAssertEqual(clock.garden.unlocked, [.pothos, .cactus])
        XCTAssertEqual(clock.garden.growthCount(for: .cactus), 0)
        XCTAssertTrue(clock.garden.canReplant(.pothos))
    }

    func testLegacyMatureDatesWithoutCountAllowReplantWithoutRetroactiveCredit() throws {
        let legacy = #"{"version":1,"selected":"pothos","unlocked":["pothos","cactus"],"collection":["pothos"],"growth":["pothos",50000],"history":[],"keepsakeDates":["pothos",{"firstPlantedAt":200,"maturedAt":3900}]}"#
        var clock = GardenClock(try JSONDecoder().decode(Garden.self, from: Data(legacy.utf8)))
        let card = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        XCTAssertEqual(card.growthCount, 1)
        XCTAssertEqual(card.maturedAt, Date(timeIntervalSinceReferenceDate: 3900))
        clock.replant(.pothos)
        XCTAssertEqual(clock.garden.progress(of: .pothos), 0)
        clock.start(at: 0)
        clock.finish(at: GrowthConfig.cycle(.pothos))
        let replanted = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        XCTAssertEqual(replanted.growthCount, 2)
        XCTAssertEqual(replanted.firstPlantedAt, card.firstPlantedAt)
        XCTAssertEqual(replanted.maturedAt, card.maturedAt)
    }

    #if DEBUG
    func testAcceleratedMaturityUsesWallTimeOfCrossingBeforeRateChange() throws {
        var clock = GardenClock()
        let start = Date(timeIntervalSinceReferenceDate: 86400 - 31)
        clock.start(at: 0, date: start)
        clock.toggleAcceleration(at: 0, date: start)
        clock.toggleAcceleration(at: 36, date: start.addingTimeInterval(36))
        let keepsake = try XCTUnwrap(clock.garden.keepsake(for: .pothos))
        XCTAssertEqual(keepsake.maturedAt, start.addingTimeInterval(30))
        XCTAssertEqual(keepsake.growthCount, 1)
    }
    #endif
}
