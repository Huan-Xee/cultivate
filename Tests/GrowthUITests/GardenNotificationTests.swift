import GrowthCore
import UserNotifications
import XCTest
@testable import GrowthUI

final class GardenNotificationTests: XCTestCase {
    @MainActor
    func testRareVariantUsesTheExistingMaturitySwitch() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = NotificationPreferences(defaults: defaults)
        let message = GardenNotificationMessage.make(for: [.plantMatured(.pothos)], preferences: preferences,
                                                      newMutations: [.pothos], growthCount: { _ in 2 })
        XCTAssertTrue(message?.body.contains("水晶绿萝") == true)
        XCTAssertTrue(message?.body.contains("银斑垂藤") == true)
        preferences.plantMaturity = false
        XCTAssertNil(GardenNotificationMessage.make(for: [.plantMatured(.pothos)], preferences: preferences,
                                                     newMutations: [.pothos]))
    }

    @MainActor
    func testFirstPermissionPromptIsSharedAndSubmitsOneSilentNotification() async throws {
        let name = "GrowthNotificationTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let center = RecordingDelivery(permission: .notDetermined)
        let asked = expectation(description: "Permission prompt")
        center.onPrompt = { asked.fulfill() }
        let delivered = expectation(description: "Immediate local notification")
        center.onDelivery = { delivered.fulfill() }
        let notifications = GardenNotifications(preferences: NotificationPreferences(defaults: defaults), center: center)
        notifications.requestPermissionIfNeeded()
        await fulfillment(of: [asked], timeout: 2)
        notifications.requestPermissionIfNeeded()
        notifications.receive([.plantMatured(.pothos), .seedUnlocked(.cactus), .planterUnlocked(.moon)])
        XCTAssertTrue(center.requests.isEmpty)
        center.answerPrompt(granted: true)
        await fulfillment(of: [delivered], timeout: 2)

        XCTAssertEqual(center.promptCount, 1)
        XCTAssertEqual(center.requests.count, 1)
        let request = try XCTUnwrap(center.requests.first)
        XCTAssertFalse(request.identifier.isEmpty)
        XCTAssertNil(request.trigger)
        XCTAssertNil(request.content.sound)
        let text = request.content.title + " " + request.content.body
        XCTAssertTrue(text.contains(Species.pothos.name))
        XCTAssertTrue(text.contains(Species.cactus.name))
        XCTAssertTrue(text.contains(Planter.moon.name))
    }

    @MainActor
    func testDeniedSystemPermissionSuppressesDeliveryWithoutReprompting() async throws {
        let name = "GrowthNotificationTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let center = RecordingDelivery(permission: .denied)
        center.onPrompt = { XCTFail("System permission was already denied") }
        let readPermission = expectation(description: "Read system notification status")
        center.onRead = { readPermission.fulfill() }
        let notifications = GardenNotifications(preferences: NotificationPreferences(defaults: defaults), center: center)
        notifications.receive([.planterUnlocked(.porcelain)])
        await fulfillment(of: [readPermission], timeout: 2)
        await Task.yield()
        XCTAssertEqual(center.promptCount, 0)
        XCTAssertTrue(center.requests.isEmpty)
    }

    @MainActor
    func testThreeIndependentPreferencesFilterAndPersistEveryCombination() throws {
        let name = "GrowthNotificationTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = NotificationPreferences(defaults: defaults)
        XCTAssertTrue(prefs.plantMaturity)
        XCTAssertTrue(prefs.plantUnlock)
        XCTAssertTrue(prefs.planterUnlock)
        let events: [GardenMilestone] = [
            .plantMatured(.pothos), .seedUnlocked(.cactus),
            .planterUnlocked(.porcelain), .planterUnlocked(.moon)
        ]
        XCTAssertNil(GardenNotificationMessage.make(for: [], preferences: prefs))
        for maturity in [false, true] {
            for seeds in [false, true] {
                for pots in [false, true] {
                    prefs.plantMaturity = maturity
                    prefs.plantUnlock = seeds
                    prefs.planterUnlock = pots
                    let restored = NotificationPreferences(defaults: defaults)
                    XCTAssertEqual(restored.plantMaturity, maturity)
                    XCTAssertEqual(restored.plantUnlock, seeds)
                    XCTAssertEqual(restored.planterUnlock, pots)
                    let message = GardenNotificationMessage.make(for: events, preferences: restored)
                    XCTAssertEqual(message != nil, maturity || seeds || pots)
                    if let message {
                        let text = message.title + " " + message.body
                        XCTAssertEqual(text.contains(Species.pothos.name), maturity)
                        XCTAssertEqual(text.contains(Species.cactus.name), seeds)
                        XCTAssertEqual(text.contains(Planter.porcelain.name), pots)
                        XCTAssertEqual(text.contains(Planter.moon.name), pots)
                    }
                }
            }
        }
    }

    @MainActor
    func testLiveTickSavesBeforeNotifyingAndRelaunchDoesNotRepeat() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var clock = GardenClock()
        clock.start(at: 0)
        clock.pause(at: GrowthConfig.cycle(.pothos) - 0.05)
        try file.save(clock.garden)

        let model = GardenModel(file: file)
        let reached = expectation(description: "Live timer reaches maturity")
        var batches: [[GardenMilestone]] = []
        model.onMilestones = { events in
            batches.append(events)
            let stored = try? file.load()
            XCTAssertTrue(stored?.collection.contains(.pothos) == true)
            XCTAssertTrue(stored?.unlocked.contains(.cactus) == true)
            reached.fulfill()
        }
        model.primary()
        await fulfillment(of: [reached], timeout: 3)
        model.shutdown()
        let reopened = GardenModel(file: file)
        reopened.onMilestones = { batches.append($0) }
        XCTAssertFalse(reopened.clock.running)
        reopened.primary()
        reopened.finish()
        XCTAssertEqual(batches, [[.plantMatured(.pothos), .seedUnlocked(.cactus)]])
    }

    @MainActor
    func testFailedCheckpointDefersNoticeUntilSuccessfulSave() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        var clock = GardenClock()
        clock.start(at: 0)
        clock.pause(at: 1799.99)
        try file.save(clock.garden)
        let model = GardenModel(file: file)
        var batches: [[GardenMilestone]] = []
        model.onMilestones = { batches.append($0) }

        let manager = FileManager.default
        let backup = folder.appendingPathComponent("backup.json")
        try manager.moveItem(at: file.url, to: backup)
        try manager.createDirectory(at: file.url, withIntermediateDirectories: false)
        model.primary()
        try await Task.sleep(nanoseconds: 50_000_000)
        model.primary()
        XCTAssertTrue(model.clock.canUse(.porcelain))
        XCTAssertNotNil(model.storageMessage)
        XCTAssertTrue(batches.isEmpty)
        try manager.removeItem(at: file.url)
        try manager.moveItem(at: backup, to: file.url)
        model.finish()
        model.shutdown()
        XCTAssertNil(model.storageMessage)
        XCTAssertEqual(batches, [[.planterUnlocked(.porcelain)]])
        XCTAssertTrue(GardenClock(try file.load()).canUse(.porcelain))
    }

    @MainActor
    func testLoadingLegacySaveDoesNotAnnounceRestoredUnlocks() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = GardenFile(url: folder.appendingPathComponent("garden.json"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let legacy = #"""
        {"version":1,"selected":"pothos","unlocked":["pothos"],"collection":[],"growth":["pothos",7200],
         "history":[{"id":"00000000-0000-4000-8000-000000000001","plant":"pothos","started":0,"elapsed":7200,"finished":7200}]}
        """#
        try Data(legacy.utf8).write(to: file.url)
        let model = GardenModel(file: file)
        model.onMilestones = { XCTFail("加载旧存档后收到历史提醒：\($0)") }
        XCTAssertTrue(model.garden.collection.contains(.pothos))
        XCTAssertTrue(model.garden.unlocked.contains(.cactus))
        XCTAssertTrue(model.clock.canUse(.moon))
        model.primary()
        model.primary()
        model.finish()
    }
}

@MainActor
private final class RecordingDelivery: GardenNotificationDelivery {
    private var permission: GardenNotificationPermission
    private var answer: CheckedContinuation<Bool, Never>?
    var onRead: (() -> Void)?
    var onPrompt: (() -> Void)?
    var onDelivery: (() -> Void)?
    private(set) var promptCount = 0
    private(set) var requests: [UNNotificationRequest] = []

    init(permission: GardenNotificationPermission) {
        self.permission = permission
    }

    func currentPermission() async -> GardenNotificationPermission {
        onRead?()
        return permission
    }

    func requestAlerts() async throws -> Bool {
        promptCount += 1
        return await withCheckedContinuation { continuation in
            answer = continuation
            onPrompt?()
        }
    }

    func answerPrompt(granted: Bool) {
        permission = granted ? .allowed : .denied
        answer?.resume(returning: granted)
        answer = nil
    }

    func deliver(_ request: UNNotificationRequest) {
        requests.append(request)
        onDelivery?()
    }
}
