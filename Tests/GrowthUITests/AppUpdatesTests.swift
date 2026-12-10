import XCTest
@testable import GrowthUI

final class AppUpdatesTests: XCTestCase {
    func testOnlyStableReleaseFromTheProjectIsAccepted() throws {
        let root = "https://github.com/Huan-Xee/cultivate/releases/tag/"
        XCTAssertEqual(try PublishedVersion.fromReleaseURL(URL(string: root + "v1.10.0")), "1.10.0")
        XCTAssertTrue(try PublishedVersion.isNewer("1.10", than: "1.9.8"))
        XCTAssertFalse(try PublishedVersion.isNewer("1.10.0", than: "1.10"))
        XCTAssertFalse(try PublishedVersion.isNewer("1.1", than: "1.10"))
        for url in [root + "v1.7.0-beta", root + "v1..0", root + "+1", root + "v1.2.3.4",
                    "https://example.com/Huan-Xee/cultivate/releases/tag/v9",
                    "https://github.com/other/cultivate/releases/tag/v9",
                    "http://github.com/Huan-Xee/cultivate/releases/tag/v9",
                    "https://github.com/Huan-Xee/cultivate/releases/latest"] {
            XCTAssertThrowsError(try PublishedVersion.fromReleaseURL(URL(string: url)), url)
        }
    }

    @MainActor
    func testLaunchChecksOnceAndManualRequestCanJoinThePendingCheck() async {
        let suite = "GrowthUpdateTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let driver = RecordingUpdateDriver()
        let fetching = expectation(description: "start preflight")
        let submitted = expectation(description: "present update")
        driver.onCheck = { submitted.fulfill() }
        var reply: CheckedContinuation<String, Never>?
        let updates = AppUpdates(version: "1.5", defaults: defaults, driver: driver, fetch: {
            await withCheckedContinuation { reply = $0; fetching.fulfill() }
        }, report: { _, _ in XCTFail("A newer release should use the installer") })

        updates.start()
        updates.start()
        XCTAssertTrue(updates.isChecking)
        await fulfillment(of: [fetching], timeout: 2)
        updates.checkManually()
        reply?.resume(returning: "1.6")
        await fulfillment(of: [submitted], timeout: 2)
        XCTAssertEqual(driver.checks, [true])
        XCTAssertFalse(updates.isChecking)
        driver.showOfferedVersion?("1.6")
        XCTAssertEqual(updates.availableVersion, "1.6")
        driver.showOfferedVersion?(nil)
        XCTAssertNil(updates.availableVersion)
    }

    @MainActor
    func testAutomaticUpdateIsSilentAndPreferenceSurvivesRelaunch() async {
        let suite = "GrowthUpdateTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let driver = RecordingUpdateDriver()
        let offered = expectation(description: "offer an automatic update")
        driver.onCheck = { offered.fulfill() }
        let updates = AppUpdates(version: "1.5", defaults: defaults, driver: driver,
                                 fetch: { "1.6.0" }, report: { _, _ in XCTFail("Unexpected alert") })
        updates.start()
        await fulfillment(of: [offered], timeout: 2)
        XCTAssertEqual(driver.checks, [false])
        updates.setAutomaticallyChecks(false)

        let current = expectation(description: "manual up-to-date feedback")
        var fetchCount = 0
        let reopened = AppUpdates(version: "1.5", defaults: defaults, driver: RecordingUpdateDriver(),
                                  fetch: { fetchCount += 1; return "1.1.0" }, report: { title, _ in
            XCTAssertEqual(title, "当前已是最新版本")
            current.fulfill()
        })
        XCTAssertFalse(reopened.automaticallyChecks)
        reopened.start()
        XCTAssertFalse(reopened.isChecking)
        reopened.checkManually()
        await fulfillment(of: [current], timeout: 2)
        XCTAssertEqual(fetchCount, 1)
    }

    @MainActor
    func testOfflineFailureOnlyReportsOnManualCheck() async {
        let suite = "GrowthUpdateTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let driver = RecordingUpdateDriver()
        let failed = expectation(description: "manual error feedback")
        let updates = AppUpdates(version: "1.5", defaults: defaults, driver: driver,
                                 fetch: { throw URLError(.notConnectedToInternet) }, report: { title, _ in
            XCTAssertEqual(title, "未能检查更新")
            failed.fulfill()
        })
        updates.start()
        while updates.isChecking { await Task.yield() }
        updates.checkManually()
        await fulfillment(of: [failed], timeout: 2)
        XCTAssertTrue(driver.checks.isEmpty)
    }
}

@MainActor
private final class RecordingUpdateDriver: AppUpdateDriver {
    var showOfferedVersion: ((String?) -> Void)?
    var sessionInProgress = false
    var checks: [Bool] = []
    var onCheck: (() -> Void)?

    func check(userInitiated: Bool) {
        checks.append(userInitiated)
        onCheck?()
    }
}
