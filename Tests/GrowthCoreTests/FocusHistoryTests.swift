import Foundation
import XCTest
@testable import GrowthCore

final class FocusHistoryTests: XCTestCase {
    func testRunningIntervalCrossingMidnightCountsOnlyRealFocus() throws {
        let calendar = FocusDates.local
        let midnight = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 2)))
        var clock = GardenClock()
        clock.start(at: 0, date: midnight.addingTimeInterval(-12.25))
        clock.pause(at: 15, date: midnight.addingTimeInterval(2.75))
        clock.resume(at: 86_400)
        let next = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: midnight))
        clock.sleep(at: 86_403, date: next.addingTimeInterval(8))
        clock.wake(at: 95_000)
        clock.finish(at: 95_001, date: next.addingTimeInterval(8_605))
        let session = try XCTUnwrap(clock.garden.history.first)
        XCTAssertTrue(session.hasValidDailyFocus)
        XCTAssertEqual(session.dailyFocus, ["2026-12-01": 12.25, "2026-12-02": 2.75, "2026-12-03": 4])
        XCTAssertEqual(session.elapsed, 19)
        let history = FocusHistory(clock.garden.history)
        XCTAssertEqual(history.days["2026-12-03"]?.byPlant[.pothos], 4)
        XCTAssertFalse(try XCTUnwrap(history.days["2026-12-01"]).includesLegacyFocus)
    }

    func testStoredDaysRespectLocalMidnightsAcrossDaylightSaving() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 23)))
        let end = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        var clock = GardenClock()
        clock.start(at: 0, date: start)
        var session = try XCTUnwrap(clock.garden.active)
        session.recordFocus(end.timeIntervalSince(start), ending: end, calendar: calendar)
        XCTAssertEqual(session.dailyFocus, ["2026-03-07": 3_600, "2026-03-08": 82_800, "2026-03-09": 86_400])
        XCTAssertEqual(FocusHistory([session]).days["2026-03-08"]?.seconds, 82_800)
    }

    func testResumingLegacyCheckpointPreservesOldAndNewDates() throws {
        let calendar = FocusDates.local
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 4, day: 1, hour: 12)))
        let legacy = """
        {"version":1,"selected":"pothos","unlocked":["pothos"],"collection":[],"growth":["pothos",70.5],"history":[],
         "active":{"id":"86550B66-7E32-4601-A51E-7C231686834C","plant":"pothos","started":\(start.timeIntervalSinceReferenceDate),"elapsed":70.5}}
        """
        var clock = GardenClock(try JSONDecoder().decode(Garden.self, from: Data(legacy.utf8)))
        clock.resume(at: 1)
        let later = try XCTUnwrap(calendar.date(byAdding: .day, value: 4, to: start))
        clock.pause(at: 5, date: later)
        let saved = try JSONEncoder().encode(clock.garden)
        var restored = GardenClock(try JSONDecoder().decode(Garden.self, from: saved))
        XCTAssertFalse(restored.running)
        restored.finish(at: 100_000, date: later)
        let days = FocusHistory(restored.garden.history).days
        XCTAssertEqual(days["2026-04-01"]?.seconds, 70.5)
        XCTAssertEqual(days["2026-04-01"]?.includesLegacyFocus, true)
        XCTAssertEqual(days["2026-04-05"]?.seconds, 4)
        XCTAssertEqual(days["2026-04-05"]?.includesLegacyFocus, false)
        XCTAssertTrue(try XCTUnwrap(restored.garden.history.first).hasValidDailyFocus)
    }

    func testBackupBreakdownRejectsBadDatesAndDurations() throws {
        for (date, value) in [("2026-02-29", 2), ("2026-01-01", -1), ("2026-01-01", 4), ("2026-1-2", 1)] {
            let json = """
            {"id":"86550B66-7E32-4601-A51E-7C231686834C","plant":"pothos","started":100,"elapsed":3,
             "dailyFocus":{"\(date)":\(value)}}
            """
            let session = try JSONDecoder().decode(Session.self, from: Data(json.utf8))
            XCTAssertFalse(session.hasValidDailyFocus, json)
        }
    }

    #if DEBUG
    func testAccelerationDoesNotMultiplyDailyFocus() throws {
        var clock = GardenClock()
        clock.toggleAcceleration(at: 0)
        let noon = try XCTUnwrap(FocusDates.local.date(from: DateComponents(year: 2026, month: 6, day: 7, hour: 12)))
        clock.start(at: 0, date: noon)
        clock.advance(to: 15.75, date: noon.addingTimeInterval(15.75))
        let session = try XCTUnwrap(clock.garden.active)
        XCTAssertEqual(session.dailyFocus, ["2026-06-07": 15.75])
        XCTAssertEqual(clock.garden.growth[.pothos], 15.75 * GrowthConfig.acceleratedRate)
    }
    #endif
}
