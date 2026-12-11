import Foundation
import XCTest
@testable import GrowthCore

final class FocusReportTests: XCTestCase {
    func testWeekSplitsMidnightIncludesPausedFocusAndDatesFirstUnlocks() throws {
        let calendar = FocusDates.local
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 7)))
        let tuesday = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: monday))
        let nextMonday = try XCTUnwrap(calendar.date(byAdding: .day, value: 7, to: monday))
        var clock = GardenClock()
        clock.start(at: 0, date: monday.addingTimeInterval(-600))
        clock.finish(at: 4_200, date: monday.addingTimeInterval(3_600))
        clock.select(.cactus)
        clock.start(at: 10_000, date: tuesday)
        clock.pause(at: 14_000, date: tuesday.addingTimeInterval(4_000))
        clock.meet(.cat, at: monday)
        clock.meet(.cat, at: nextMonday)
        clock.meet(.bird, at: nextMonday)
        let report = FocusReport(garden: clock.garden, period: .week, date: tuesday)
        XCTAssertEqual(report.days.map(\.seconds), [3_600, 4_000, 0, 0, 0, 0, 0])
        XCTAssertEqual(report.seconds, 7_600)
        XCTAssertEqual(report.previousSeconds, 600)
        XCTAssertEqual(report.activeDays, 2)
        XCTAssertEqual(report.favorite, .cactus)
        XCTAssertEqual(report.favoriteSeconds, 4_000)
        XCTAssertEqual(report.bestDay?.key, "2026-12-08")
        XCTAssertEqual(report.discoveries.plants, [.pothos])
        XCTAssertEqual(report.discoveries.pots, [.porcelain, .moon])
        XCTAssertEqual(report.discoveries.visitors, [.cat])
        XCTAssertFalse(report.includesLegacyFocus)
        clock.finish(at: 30_000, date: nextMonday)
        let finished = FocusReport(garden: clock.garden, period: .week, date: tuesday)
        XCTAssertEqual(finished.seconds, report.seconds)
        let following = FocusReport(garden: clock.garden, period: .week, date: nextMonday)
        XCTAssertEqual(following.discoveries.visitors, [.bird])
        XCTAssertEqual(following.previousSeconds, 7_600)
        XCTAssertTrue(following.discoveries.pots.isEmpty)
    }

    func testCrossYearWeekAndLeapMonthHaveCompleteEmptyTimelines() throws {
        let calendar = FocusDates.local
        let january = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)))
        let week = FocusReport(garden: Garden(), period: .week, date: january)
        XCTAssertEqual(week.days.first?.key, "2025-12-29")
        XCTAssertEqual(week.days.last?.key, "2026-01-04")
        XCTAssertEqual(week.days.count, 7)
        let february = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 2, day: 10)))
        let month = FocusReport(garden: Garden(), period: .month, date: february)
        XCTAssertEqual(month.days.count, 29)
        XCTAssertEqual(month.days.last?.key, "2024-02-29")
        XCTAssertNil(month.bestDay)
        XCTAssertNil(month.favorite)
        XCTAssertEqual(month.discoveries.count, 0)
    }

    func testLegacyStartDayContributesTimeWithoutInventingDiscoveryDates() throws {
        let start = try XCTUnwrap(FocusDates.local.date(from: DateComponents(year: 2024, month: 3, day: 31, hour: 23)))
        let json = """
        {"version":1,"selected":"pothos","unlocked":["pothos","cactus"],"collection":["pothos"],
         "growth":["pothos",4200],"history":[{"id":"A97979FB-B3AE-4C5C-973D-1AB805103E65",
         "plant":"pothos","elapsed":4200,"started":\(start.timeIntervalSinceReferenceDate),
         "finished":\(start.addingTimeInterval(8_000).timeIntervalSinceReferenceDate)}]}
        """
        let clock = GardenClock(try JSONDecoder().decode(Garden.self, from: Data(json.utf8)))
        let report = FocusReport(garden: clock.garden, period: .month, date: start)
        XCTAssertEqual(report.seconds, 4_200)
        XCTAssertTrue(report.includesLegacyFocus)
        XCTAssertEqual(report.bestDay?.key, "2024-03-31")
        XCTAssertEqual(report.discoveries.count, 0)
    }
}
