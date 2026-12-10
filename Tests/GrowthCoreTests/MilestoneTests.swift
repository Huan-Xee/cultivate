import XCTest
@testable import GrowthCore

final class MilestoneTests: XCTestCase {
    func testOnlyRunningTimeCrossesMilestonesAcrossSleepAndPause() {
        var clock = GardenClock()
        clock.start(at: 10)
        XCTAssertEqual(clock.advance(to: 1809.75), [])
        XCTAssertEqual(clock.sleep(at: 1810), [.planterUnlocked(.porcelain)])
        XCTAssertEqual(clock.advance(to: 40_000), [])
        clock.wake(at: 50_000)
        XCTAssertEqual(clock.pause(at: 51_800), [.plantMatured(.pothos), .seedUnlocked(.cactus)])
        XCTAssertEqual(clock.finish(at: 60_000), [])
        XCTAssertEqual(clock.garden.selected, .pothos)
        XCTAssertEqual(clock.garden.progress(of: .cactus), 0)

        clock.start(at: 70_000)
        XCTAssertEqual(clock.finish(at: 73_600), [.planterUnlocked(.moon)])
        XCTAssertEqual(clock.focusSeconds, 7200)
    }

    func testOneDelayedFinishReportsEveryNewMilestoneOnce() {
        var clock = GardenClock()
        clock.start(at: 0)
        XCTAssertEqual(clock.finish(at: 7200), [
            .plantMatured(.pothos), .seedUnlocked(.cactus),
            .planterUnlocked(.porcelain), .planterUnlocked(.moon)
        ])
        XCTAssertEqual(clock.finish(at: 7201), [])
        clock.start(at: 8000)
        XCTAssertEqual(clock.advance(to: 15_200), [.planterUnlocked(.willow)])
        XCTAssertEqual(clock.finish(at: 15_201), [])

        var time = 20_000.0
        for plant in Species.allCases.dropFirst() {
            clock.select(plant)
            clock.start(at: time)
            time += GrowthConfig.cycle(plant)
            var expected: [GardenMilestone] = [.plantMatured(plant)]
            if let successor = plant.successor { expected.append(.seedUnlocked(successor)) }
            switch plant {
            case .cactus: expected.append(.planterUnlocked(.koi))
            case .strawberry: expected.append(.planterUnlocked(.lantern))
            case .tulip: expected.append(.planterUnlocked(.aurora))
            default: break
            }
            XCTAssertEqual(clock.finish(at: time), expected)
        }
    }

    #if DEBUG
    func testAcceleratedGrowthStillUsesRealTimeForPlanterAlerts() {
        var clock = GardenClock()
        clock.start(at: 0)
        XCTAssertEqual(clock.toggleAcceleration(at: 0), [])
        let matureAt = GrowthConfig.cycle(.pothos) / GrowthConfig.acceleratedRate
        XCTAssertEqual(clock.toggleAcceleration(at: matureAt), [.plantMatured(.pothos), .seedUnlocked(.cactus)])
        XCTAssertEqual(clock.pause(at: 1800), [.planterUnlocked(.porcelain)])
    }
    #endif
}
