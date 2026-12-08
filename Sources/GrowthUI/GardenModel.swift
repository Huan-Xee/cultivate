import AppKit
import GrowthCore

@MainActor
final class GardenModel: ObservableObject {
    @Published private(set) var clock: GardenClock
    @Published private(set) var storageMessage: String?
    private let file: GardenFile
    private let canSave: Bool
    private var timer: Timer?
    private var lastSave: TimeInterval = 0
    var garden: Garden { clock.garden }
    // Darwin's monotonic uptime excludes time in system sleep.
    private var now: TimeInterval { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

    init(file: GardenFile) {
        self.file = file
        do {
            clock = GardenClock(try file.load())
            canSave = true
        } catch {
            clock = GardenClock()
            canSave = false
            storageMessage = "读取存档失败，原文件已保留。\n" + error.localizedDescription
        }
    }

    private func drive() {
        timer?.invalidate()
        timer = nil
        guard clock.running else { return }
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.02
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let time = now
        clock.advance(to: time)
        if time - lastSave >= GrowthConfig.checkpointInterval { save() }
    }

    private func save() {
        guard canSave else { return }
        do {
            try file.save(garden)
            if storageMessage != nil { storageMessage = nil }
        } catch {
            storageMessage = "保存失败。\n" + error.localizedDescription
        }
        lastSave = now
    }

    func primary() {
        guard canSave else { return }
        if garden.active == nil { clock.start(at: now) }
        else if clock.running { clock.pause(at: now) }
        else { clock.resume(at: now) }
        save()
        drive()
    }
    func finish() { clock.finish(at: now); save(); drive() }
    func select(_ plant: Species) { clock.select(plant); save() }
    func selectPlanter(_ planter: Planter) { clock.selectPlanter(planter); save() }
    func sleep() { clock.sleep(at: now); save(); drive() }
    func wake() { clock.wake(at: now); drive() }
    func shutdown() { clock.pause(at: now); save(); drive() }
    #if DEBUG
    func accelerate() { clock.toggleAcceleration(at: now) }
    #endif

    var primaryTitle: String {
        garden.active == nil ? "开始" : (clock.running ? "暂停" : "继续")
    }
}

@MainActor
final class PlantScaleSettings: ObservableObject {
    static let range = 50...200
    private static let key = "plantScalePercent"
    @Published private(set) var percent: Int
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.object(forKey: Self.key) as? Int ?? 100
        percent = Self.clamped(saved)
    }

    func setPercent(_ value: Int) {
        let next = Self.clamped(value)
        guard next != percent else { return }
        percent = next
        defaults.set(next, forKey: Self.key)
    }

    func applyInput(_ text: String) {
        var input = text.folding(options: .widthInsensitive, locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if input.last == "%" { input.removeLast() }
        if let value = Int(input.trimmingCharacters(in: .whitespacesAndNewlines)) {
            setPercent(value)
        }
    }

    private static func clamped(_ value: Int) -> Int {
        min(range.upperBound, max(range.lowerBound, value))
    }
}

@MainActor
final class DesktopPreferences {
    private let defaults: UserDefaults
    let scaleSettings: PlantScaleSettings
    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.scaleSettings = PlantScaleSettings(defaults: defaults)
        defaults.register(defaults: ["plantVisible": true, "plantPinned": true])
    }
    var visible: Bool {
        get { defaults.bool(forKey: "plantVisible") }
        set { defaults.set(newValue, forKey: "plantVisible") }
    }
    var pinned: Bool {
        get { defaults.bool(forKey: "plantPinned") }
        set { defaults.set(newValue, forKey: "plantPinned") }
    }
    var origin: NSPoint? {
        get { defaults.string(forKey: "plantOrigin").map(NSPointFromString) }
        set { defaults.set(newValue.map(NSStringFromPoint), forKey: "plantOrigin") }
    }
}
