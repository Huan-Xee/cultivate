import AppKit
import Sparkle

/// GitHub's stable release redirect also works with releases that predate our appcast.
enum PublishedVersion {
    static let latest = URL(string: "https://github.com/Huan-Xee/cultivate/releases/latest")!

    static func fromReleaseURL(_ url: URL?) throws -> String {
        guard let url, url.scheme == "https", url.host?.lowercased() == "github.com",
              url.user == nil, url.password == nil, url.port == nil || url.port == 443 else {
            throw UpdateLookupError.invalidRelease
        }
        let path = url.pathComponents
        guard path.count == 6, path[1].lowercased() == "huan-xee", path[2].lowercased() == "cultivate",
              path[3] == "releases", path[4] == "tag" else { throw UpdateLookupError.invalidRelease }
        let tag = path[5]
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard components(version) != nil else { throw UpdateLookupError.invalidRelease }
        return version
    }

    static func isNewer(_ candidate: String, than installed: String) throws -> Bool {
        guard let new = components(candidate), let current = components(installed) else {
            throw UpdateLookupError.invalidRelease
        }
        return current.lexicographicallyPrecedes(new)
    }

    private static func components(_ version: String) -> [UInt]? {
        let fields = version.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(fields.count) else { return nil }
        var parts = [UInt]()
        for field in fields {
            guard !field.isEmpty, field.utf8.allSatisfy({ (48...57).contains($0) }),
                  let number = UInt(field) else { return nil }
            parts.append(number)
        }
        return parts + Array(repeating: 0, count: 3 - parts.count)
    }

    static func fetch() async throws -> String {
        var request = URLRequest(url: latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpMethod = "HEAD"
        request.httpShouldHandleCookies = false
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw UpdateLookupError.unreachable
        }
        return try fromReleaseURL(response.url)
    }
}

private enum UpdateLookupError: LocalizedError {
    case invalidRelease, unreachable

    var errorDescription: String? {
        switch self {
        case .invalidRelease: return "无法识别「生长」的正式发布版本，请稍后再试。"
        case .unreachable: return "暂时无法读取 GitHub 上的版本信息，请稍后再试。"
        }
    }
}

@MainActor
protocol AppUpdateDriver: AnyObject {
    var showOfferedVersion: ((String?) -> Void)? { get set }
    var sessionInProgress: Bool { get }
    func check(userInitiated: Bool)
}

@MainActor
private final class SparkleUpdateDriver: NSObject, AppUpdateDriver, SPUStandardUserDriverDelegate {
    private var controller: SPUStandardUpdaterController?
    var showOfferedVersion: ((String?) -> Void)?
    var sessionInProgress: Bool { controller?.updater.sessionInProgress == true }
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        let version = update.displayVersionString
        // Sparkle delivers its standard UI callbacks on the main thread.
        MainActor.assumeIsolated { showOfferedVersion?(version) }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { showOfferedVersion?(nil) }
    }

    func check(userInitiated: Bool) {
        if controller == nil {
            controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        }
        guard let controller else { return }
        if userInitiated {
            if controller.updater.canCheckForUpdates { controller.checkForUpdates(nil) }
        } else if !controller.updater.sessionInProgress {
            controller.updater.checkForUpdatesInBackground()
        }
    }
}

@MainActor
final class AppUpdates: ObservableObject {
    @Published private(set) var automaticallyChecks: Bool
    @Published private(set) var isChecking = false
    @Published private(set) var availableVersion: String?
    var isAvailable: Bool { driver != nil }

    private static let preference = "checkForCultivateUpdates"
    private let defaults: UserDefaults
    private let version: String
    private let driver: (any AppUpdateDriver)?
    private let fetch: () async throws -> String
    private let report: (String, String) -> Void
    private var started = false
    private var timer: Timer?
    private var lookup: Task<Void, Never>?
    private var requestedManually = false

    convenience init() {
        let bundle = Bundle.main
        #if DEBUG
        let driver: SparkleUpdateDriver? = nil
        #else
        let enabled = bundle.bundleIdentifier == "local.shengzhang.Growth" && bundle.bundleURL.pathExtension == "app"
        let driver = enabled ? SparkleUpdateDriver() : nil
        #endif
        self.init(version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
                  defaults: .standard, driver: driver,
                  fetch: PublishedVersion.fetch) { title, detail in
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = detail
            alert.addButton(withTitle: "好")
            NSApp.activate()
            alert.runModal()
        }
    }

    init(version: String, defaults: UserDefaults, driver: (any AppUpdateDriver)?,
         fetch: @escaping () async throws -> String, report: @escaping (String, String) -> Void) {
        self.version = version
        self.defaults = defaults
        self.driver = driver
        self.fetch = fetch
        self.report = report
        automaticallyChecks = defaults.object(forKey: Self.preference) as? Bool ?? true
        driver?.showOfferedVersion = { [weak self] version in self?.availableVersion = version }
    }

    func start() {
        guard isAvailable, !started else { return }
        started = true
        if automaticallyChecks { schedule() }
    }

    func setAutomaticallyChecks(_ enabled: Bool) {
        guard isAvailable, automaticallyChecks != enabled else { return }
        automaticallyChecks = enabled
        defaults.set(enabled, forKey: Self.preference)
        timer?.invalidate()
        timer = nil
        if enabled && started {
            schedule()
        } else if !requestedManually {
            lookup?.cancel()
            lookup = nil
            isChecking = false
        }
    }

    private func schedule() {
        let timer = Timer(timeInterval: 86_400, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check(manual: false) }
        }
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        check(manual: false)
    }

    func checkManually() { check(manual: true) }

    private func check(manual: Bool) {
        guard let driver, manual || automaticallyChecks else { return }
        if driver.sessionInProgress {
            if manual { driver.check(userInitiated: true) }
            return
        }
        requestedManually = requestedManually || manual
        guard lookup == nil else { return }
        isChecking = true
        lookup = Task {
            let result: Result<Bool, Error>
            do {
                let published = try await fetch()
                result = .success(try PublishedVersion.isNewer(published, than: version))
            } catch {
                result = .failure(error)
            }
            guard !Task.isCancelled else { return }
            let manual = requestedManually
            requestedManually = false
            lookup = nil
            isChecking = false
            switch result {
            case .success(true):
                driver.check(userInitiated: manual)
            case .success(false):
                if manual { report("当前已是最新版本", "你正在使用「生长」v" + version + "。") }
            case .failure(let error):
                if manual { report("未能检查更新", error.localizedDescription) }
            }
        }
    }

    deinit {
        timer?.invalidate()
        lookup?.cancel()
    }
}
