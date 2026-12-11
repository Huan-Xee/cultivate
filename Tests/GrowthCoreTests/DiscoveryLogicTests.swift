import XCTest
@testable import GrowthCore

final class DiscoveryLogicTests: XCTestCase {
    private let day = Date(timeIntervalSinceReferenceDate: 12 * 3600)

    // A saved, unfinished session carries its particular draw across process launches.
    // Set only the first UUID byte, preserving UUID uniqueness across the fixture's history.
    private func start(_ clock: inout GardenClock, ticket: UInt8, date: Date) throws {
        clock.start(at: 0, date: date)
        let data = try JSONEncoder().encode(clock.garden)
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var session = try XCTUnwrap(raw["active"] as? [String: Any])
        let id = try XCTUnwrap(session["id"] as? String)
        session["id"] = String(format: "%02X", ticket) + String(id.dropFirst(2))
        raw["active"] = session
        let restored = try JSONDecoder().decode(Garden.self, from: JSONSerialization.data(withJSONObject: raw))
        clock = GardenClock(restored)
        XCTAssertFalse(clock.running)
        clock.resume(at: 0)
    }

    private func backup(_ garden: Garden, changing edit: (inout [String: Any]) -> Void = { _ in }) throws -> Garden {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        let data = try JSONEncoder().encode(garden)
        var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        edit(&raw)
        try JSONSerialization.data(withJSONObject: raw).write(to: url)
        return try GardenFile.readBackup(url)
    }

    func testEveryTicketHasOneEighthChanceUntilTheSixthMaturity() {
        let tickets = UInt8.min...UInt8.max
        XCTAssertFalse(tickets.contains { MutationDraw.wins(count: 0, ticket: $0) })
        for count in 1...5 {
            let winners = tickets.filter { MutationDraw.wins(count: count, ticket: $0) }
            XCTAssertEqual(winners, Array(UInt8(0)...31))
        }
        XCTAssertTrue(tickets.allSatisfy { MutationDraw.wins(count: 6, ticket: $0) })
        XCTAssertTrue(tickets.allSatisfy { MutationDraw.wins(count: 7, ticket: $0) })
    }

    func testMutationDrawOnlyAtMaturityAndRetainsFirstDiscoveryOnReplay() throws {
        var clock = GardenClock()
        let cycle = GrowthConfig.cycle(.pothos)
        try start(&clock, ticket: 32, date: day)
        clock.finish(at: cycle, date: day.addingTimeInterval(cycle))
        XCTAssertFalse(clock.garden.canUse(.mutation, for: .pothos))
        try start(&clock, ticket: 31, date: day.addingTimeInterval(cycle))
        clock.finish(at: 10, date: day.addingTimeInterval(cycle + 10))
        XCTAssertNil(clock.garden.mutationDate(for: .pothos), "Timing a mature plant must not reroll it")

        clock.replant(.pothos)
        let next = day.addingTimeInterval(cycle + 10)
        try start(&clock, ticket: 31, date: next)
        clock.advance(to: cycle - 0.25, date: next.addingTimeInterval(cycle - 0.25))
        XCTAssertFalse(clock.garden.canUse(.mutation, for: .pothos))
        let firstDiscovery = next.addingTimeInterval(cycle)
        clock.finish(at: cycle + 3, date: firstDiscovery.addingTimeInterval(3))
        XCTAssertEqual(clock.garden.mutationDate(for: .pothos), firstDiscovery)
        XCTAssertFalse(clock.garden.canUse(.mutation, for: .cactus))
        clock.replant(.pothos)
        try start(&clock, ticket: 0, date: firstDiscovery.addingTimeInterval(3))
        clock.finish(at: cycle, date: firstDiscovery.addingTimeInterval(3 + cycle))
        XCTAssertTrue(clock.place(.pothos, in: .porcelain, variant: .mutation))
        let restored = try backup(clock.garden)
        XCTAssertEqual(restored.mutationDate(for: .pothos), firstDiscovery)
        XCTAssertEqual(restored.variant(for: .pothos), .mutation)
        XCTAssertTrue(MedalProgress(GardenClock(restored)).earned.contains(.mutation))
    }

    func testSixMissesGuaranteeMutationAndLegacyCountsRequireNoDiscoveryDate() throws {
        var clock = GardenClock()
        let cycle = GrowthConfig.cycle(.pothos)
        for count in 1...6 {
            if count > 1 { clock.replant(.pothos) }
            let startDate = day.addingTimeInterval(Double(count - 1) * cycle)
            try start(&clock, ticket: 255, date: startDate)
            clock.finish(at: cycle, date: startDate.addingTimeInterval(cycle))
            XCTAssertEqual(clock.garden.canUse(.mutation, for: .pothos), count == 6)
            XCTAssertEqual(MedalProgress(clock).earned.contains(.master), count >= 4)
            let legacy = try backup(clock.garden) { $0["discoveryDates"] = nil }
            XCTAssertNil(legacy.mutationDate(for: .pothos))
            XCTAssertEqual(legacy.canUse(.mutation, for: .pothos), count == 6)
            XCTAssertEqual(MedalProgress(GardenClock(legacy)).earned.contains(.mutation), count == 6)
        }
        XCTAssertEqual(clock.garden.mutationDate(for: .pothos), day.addingTimeInterval(6 * cycle))
    }

    func testMedalBoundariesUseOnlyEffectiveTimeAndLocalStartHour() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        var clock = GardenClock()
        let five = Date(timeIntervalSinceReferenceDate: 5 * 3600)
        clock.start(at: 0, date: five)
        clock.pause(at: 3599.75, date: five.addingTimeInterval(3599.75))
        let early = MedalProgress(clock, calendar: utc)
        XCTAssertTrue(early.earned.isEmpty)
        XCTAssertEqual(try XCTUnwrap(early.fractions[.hour]), 3599.75 / 3600, accuracy: 1e-9)
        clock.resume(at: 7200)
        clock.finish(at: 7200.25, date: five.addingTimeInterval(7200.25))
        let oneHour = MedalProgress(clock, calendar: utc)
        XCTAssertTrue(oneHour.earned.isSuperset(of: [.sprout, .hour]))
        XCTAssertFalse(oneHour.earned.contains(.owl))
        XCTAssertFalse(oneHour.earned.contains(.florist))

        let dawn = five.addingTimeInterval(86_399)
        clock.start(at: 0, date: dawn)
        XCTAssertFalse(MedalProgress(clock, calendar: utc).earned.contains(.owl))
        clock.advance(to: 0.125, date: dawn.addingTimeInterval(0.125))
        XCTAssertTrue(MedalProgress(clock, calendar: utc).earned.contains(.owl))
        for (hours, medal) in [(24.0, GardenMedal.keeper), (100.0, GardenMedal.century)] {
            let remaining = (hours - 1) * 3600
            clock.advance(to: remaining - 0.25, date: dawn.addingTimeInterval(remaining - 0.25))
            XCTAssertFalse(MedalProgress(clock, calendar: utc).earned.contains(medal))
            clock.advance(to: remaining, date: dawn.addingTimeInterval(remaining))
            XCTAssertTrue(MedalProgress(clock, calendar: utc).earned.contains(medal))
        }
        let afterRestart = MedalProgress(GardenClock(try backup(clock.garden)), calendar: utc)
        XCTAssertTrue(afterRestart.earned.isSuperset(of: [.owl, .sprout, .hour, .century, .keeper]))
        XCTAssertTrue(afterRestart.fractions.values.allSatisfy { (0...1).contains($0) })
    }

    func testVisitorsKeepFirstEncounterAndRejectInvalidDiscoveryKeys() throws {
        var clock = GardenClock()
        for (index, visitor) in GardenVisitor.allCases.enumerated() {
            let first = day.addingTimeInterval(Double(index))
            clock.meet(visitor, at: first)
            clock.meet(visitor, at: first.addingTimeInterval(60))
            XCTAssertEqual(clock.garden.date(for: visitor), first)
            XCTAssertEqual(MedalProgress(clock).earned.contains(.host), index == GardenVisitor.allCases.count - 1)
        }
        let restored = try backup(clock.garden)
        XCTAssertEqual(restored.discoveryDates, clock.garden.discoveryDates)
        XCTAssertTrue(MedalProgress(GardenClock(restored)).earned.contains(.host))
        for key in ["visitor.unknown", "visitor.cat.extra", "secret.satellite", "mutation.pothos", "other.cat"] {
            XCTAssertThrowsError(try backup(restored) { $0["discoveryDates"] = [key: 1] }, key)
        }
    }

    func testSixExactPairingsRequireTheRightPlantVariantAndPlanter() throws {
        let pairs: [(GardenSecret, Species, PlantVariant, Planter)] = [
            (.satellite, .moonDig, .original, .moon), (.petals, .lastTram, .second, .koi),
            (.constellation, .nightBloom, .fourth, .horizon), (.chimes, .lilyOfTheValley, .fourth, .aurora),
            (.honey, .sunflower, .original, .willow), (.lanterns, .pothos, .second, .lantern)
        ]
        var clock = GardenClock()
        var next = day
        for plant in Species.allCases {
            clock.select(plant)
            for count in 1...4 {
                if count > 1 { clock.replant(plant) }
                clock.start(at: 0, date: next)
                let cycle = GrowthConfig.cycle(plant)
                next = next.addingTimeInterval(cycle)
                clock.finish(at: cycle, date: next)
            }
        }
        XCTAssertTrue(MedalProgress(clock).earned.contains(.florist))
        XCTAssertEqual(pairs.count, GardenSecret.allCases.count)
        for (index, pair) in pairs.enumerated() {
            let (secret, plant, variant, pot) = pair
            let otherPlant: Species = plant == .pothos ? .cactus : .pothos
            XCTAssertTrue(clock.place(otherPlant, in: pot, variant: variant))
            XCTAssertFalse(clock.discover(secret))
            XCTAssertTrue(clock.place(plant, in: pot, variant: variant == .original ? .second : .original))
            XCTAssertFalse(clock.discover(secret))
            XCTAssertTrue(clock.place(plant, in: .terracotta, variant: variant))
            XCTAssertFalse(clock.discover(secret))
            XCTAssertNil(clock.garden.date(for: secret))
            XCTAssertTrue(clock.place(plant, in: pot, variant: variant))
            XCTAssertEqual(clock.garden.activeSecrets, [secret])
            XCTAssertTrue(clock.discover(secret, at: next))
            clock.discover(secret, at: next.addingTimeInterval(120))
            XCTAssertEqual(clock.garden.date(for: secret), next)
            XCTAssertEqual(MedalProgress(clock).earned.contains(.detective), index == pairs.count - 1)
        }
        let restored = try backup(clock.garden)
        XCTAssertEqual(restored.discoveryDates, clock.garden.discoveryDates)
        XCTAssertTrue(MedalProgress(GardenClock(restored)).earned.contains(.detective))
    }

    func testMatureDisplayCanRevealSecretWhileSamePlantIsGrowingAgain() throws {
        var clock = GardenClock()
        for count in 1...2 {
            if count > 1 { clock.replant(.pothos) }
            clock.start(at: 0)
            clock.finish(at: 18_000)
        }
        XCTAssertTrue(clock.place(.pothos, in: .lantern, variant: .second))
        clock.replant(.pothos)
        clock.start(at: 0)
        clock.advance(to: 10)
        let session = clock.garden.active
        XCTAssertFalse(clock.discover(.lanterns))
        XCTAssertTrue(clock.addDisplay(.pothos, variant: .original, in: .lantern))
        XCTAssertFalse(clock.discover(.lanterns))
        XCTAssertTrue(clock.addDisplay(.pothos, variant: .second, in: .lantern))
        XCTAssertTrue(clock.discover(.lanterns, at: day))
        let selected = try XCTUnwrap(clock.garden.displays.last)
        clock.removeDisplay(selected.id)
        XCTAssertFalse(clock.garden.activeSecrets.contains(.lanterns))
        XCTAssertEqual(clock.garden.date(for: GardenSecret.lanterns), day)
        XCTAssertEqual(clock.garden.active, session)
        XCTAssertTrue(clock.running)
    }
}
