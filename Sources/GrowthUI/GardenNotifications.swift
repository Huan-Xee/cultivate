import AppKit
import GrowthCore
import OSLog
import UserNotifications

enum GardenNotificationPermission {
    case unknown, notDetermined, allowed, denied, unavailable
}

@MainActor
protocol GardenNotificationDelivery {
    func currentPermission() async -> GardenNotificationPermission
    func requestAlerts() async throws -> Bool
    func deliver(_ request: UNNotificationRequest)
}

private struct SystemGardenNotificationDelivery: GardenNotificationDelivery {
    let center: UNUserNotificationCenter
    nonisolated static let logger = Logger(subsystem: "local.shengzhang.Growth", category: "notifications")

    func currentPermission() async -> GardenNotificationPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional: return .allowed
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .unavailable
        }
    }

    func requestAlerts() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert])
    }

    func deliver(_ request: UNNotificationRequest) {
        center.add(request) { error in
            if let error { Self.logger.error("无法提交通知：\(error.localizedDescription, privacy: .public)") }
        }
    }
}

struct GardenNotificationMessage {
    let identifier: String
    let title: String
    let body: String

    // Fold events earned on the same timer tick into one banner, respecting each switch.
    @MainActor static func make(for events: [GardenMilestone], preferences: NotificationPreferences,
                                newMutations: Set<Species> = [], growthCount: (Species) -> Int = { _ in 0 }) -> Self? {
        let enabled = events.filter { $0.isEnabled(in: preferences) }
        guard let first = enabled.first else { return nil }
        let others = enabled.dropFirst()
        var details = others.map(\.headline)
        if case .plantMatured(let plant) = first {
            if newMutations.contains(plant) { details.insert("发现隐藏变异「" + plant.mutationName + "」", at: 0) }
            let count = growthCount(plant)
            if let variant = PlantVariant.allCases.first(where: { $0 != .original && $0 != .mutation && $0.requiredMaturities == count }) {
                details.insert("解锁「\(variant.name(for: plant))」外观和「\(KeepsakeGrade(growthCount: count).name)」闪卡", at: 0)
            }
        }
        let body = details.isEmpty ? first.detail : details.joined(separator: "，") + "。"
        return Self(identifier: "garden." + enabled.map(\.notificationID).joined(separator: "."),
                    title: first.headline, body: body)
    }
}

private extension GardenMilestone {
    @MainActor func isEnabled(in preferences: NotificationPreferences) -> Bool {
        switch self {
        case .plantMatured: return preferences.plantMaturity
        case .seedUnlocked: return preferences.plantUnlock
        case .planterUnlocked: return preferences.planterUnlock
        }
    }

    var notificationID: String {
        switch self {
        case .plantMatured(let plant): return "mature-" + plant.rawValue
        case .seedUnlocked(let plant): return "seed-" + plant.rawValue
        case .planterUnlocked(let pot): return "pot-" + pot.rawValue
        }
    }

    var headline: String {
        switch self {
        case .plantMatured(.lastTram): return "盆栽末班车进站了"
        case .plantMatured(.moonDig): return "月面小龙化石已出土"
        case .plantMatured(let plant): return "\(plant.name)长成了"
        case .seedUnlocked(let plant): return plant.name + (plant.isDiorama ? "已解锁" : "种子已解锁")
        case .planterUnlocked(let pot): return "\(pot.name)已解锁"
        }
    }

    var detail: String {
        switch self {
        case .plantMatured: return "已收入「我的植物」，可以继续摆在桌面上。"
        case .seedUnlocked(let plant):
            return plant.isDiorama ? "结束本次计时后，到「我的植物」开始养这处微景观。" : "结束本次计时后，到「我的植物」就能选这颗新种子。"
        case .planterUnlocked(let pot):
            return "累计专注已满 \(pot.unlockMinutes) 分钟，可以到「我的花盆」换上它。"
        }
    }
}

@MainActor
final class GardenNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    let preferences: NotificationPreferences
    var growthCount: (Species) -> Int = { _ in 0 }
    @Published private(set) var permission: GardenNotificationPermission = .unknown
    private let center: (any GardenNotificationDelivery)?
    private var checkingPermission = false
    private var shouldRequest = false
    private var waitingForPermission = [([GardenMilestone], Set<Species>)]()

    override convenience init() {
        // UNUserNotificationCenter requires a bundled application. Keep swift run usable too.
        let native = Bundle.main.bundleURL.pathExtension == "app" ? UNUserNotificationCenter.current() : nil
        self.init(preferences: NotificationPreferences(),
                  center: native.map { SystemGardenNotificationDelivery(center: $0) })
        native?.delegate = self
    }

    init(preferences: NotificationPreferences, center: (any GardenNotificationDelivery)?) {
        self.preferences = preferences
        self.center = center
        super.init()
        if center == nil { permission = .unavailable }
    }

    func refreshPermission() { checkPermission(requestIfNeeded: false) }

    func requestPermissionIfNeeded() {
        guard preferences.anyEnabled else { return }
        checkPermission(requestIfNeeded: true)
    }

    func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func receive(_ events: [GardenMilestone], newMutations: Set<Species> = []) {
        let enabled = events.filter { $0.isEnabled(in: preferences) }
        guard center != nil, !enabled.isEmpty else { return }
        if permission == .allowed {
            deliver(enabled, mutations: newMutations)
        } else {
            waitingForPermission.append((enabled, newMutations))
            checkPermission(requestIfNeeded: true)
        }
    }

    private func checkPermission(requestIfNeeded: Bool) {
        guard let center else { return }
        shouldRequest = shouldRequest || requestIfNeeded
        guard !checkingPermission else { return }
        checkingPermission = true
        Task {
            var status = await center.currentPermission()
            if status == .notDetermined, shouldRequest, preferences.anyEnabled {
                do {
                    status = try await center.requestAlerts() ? .allowed : .denied
                } catch {
                    status = .unavailable
                    SystemGardenNotificationDelivery.logger.error("无法申请通知权限：\(error.localizedDescription, privacy: .public)")
                }
            }
            permission = status
            checkingPermission = false
            shouldRequest = false
            let waiting = waitingForPermission
            waitingForPermission.removeAll()
            if status == .allowed {
                for (events, mutations) in waiting { deliver(events, mutations: mutations) }
            }
        }
    }

    private func deliver(_ events: [GardenMilestone], mutations: Set<Species>) {
        guard let message = GardenNotificationMessage.make(for: events, preferences: preferences,
                                                           newMutations: mutations, growthCount: growthCount) else { return }
        let content = UNMutableNotificationContent()
        content.title = message.title
        content.body = message.body
        center?.deliver(UNNotificationRequest(identifier: message.identifier, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
