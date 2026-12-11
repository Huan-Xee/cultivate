import AppKit
import GrowthCore

@MainActor
final class GardenModel: ObservableObject {
    @Published private(set) var clock: GardenClock
    @Published private(set) var storageMessage: String?
    var onMilestones: ([GardenMilestone]) -> Void = { _ in }
    var onTimerStarted: (() -> Void)?
    private let file: GardenFile
    private var canSave: Bool
    private var timer: Timer?
    private var lastSave: TimeInterval = 0
    private var knownMutations: Set<Species> = []
    private(set) var newMutations: Set<Species> = []
    private var pendingMilestones: [GardenMilestone] = []
    var garden: Garden { clock.garden }
    // Darwin's monotonic uptime excludes time in system sleep.
    private var now: TimeInterval { Double(DispatchTime.now().uptimeNanoseconds) / 1e9 }

    init(file: GardenFile) {
        self.file = file
        do {
            clock = GardenClock(try file.load())
            canSave = true
            knownMutations = Set(garden.collection.filter { garden.canUse(.mutation, for: $0) })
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
        let milestones = clock.advance(to: time)
        if !milestones.isEmpty || time - lastSave >= GrowthConfig.checkpointInterval {
            save(milestones)
        }
    }

    private func save(_ milestones: [GardenMilestone] = []) {
        guard canSave else { return }
        pendingMilestones.append(contentsOf: milestones)
        do {
            try file.save(garden)
            if storageMessage != nil { storageMessage = nil }
            // Commit the unlock before showing it. A failed checkpoint keeps
            // the pending events for the next successful save.
            if !pendingMilestones.isEmpty {
                let committed = pendingMilestones
                pendingMilestones.removeAll()
                let mutations = Set(garden.collection.filter { garden.canUse(.mutation, for: $0) })
                newMutations = mutations.subtracting(knownMutations)
                knownMutations = mutations
                onMilestones(committed)
                newMutations.removeAll()
            }
        } catch {
            storageMessage = "保存失败。\n" + error.localizedDescription
        }
        lastSave = now
    }

    func primary() {
        guard canSave else { return }
        if clock.running {
            save(clock.pause(at: now))
        } else {
            if garden.active == nil { clock.start(at: now) }
            else { clock.resume(at: now) }
            save()
            onTimerStarted?()
        }
        drive()
    }
    func finish() { save(clock.finish(at: now)); drive() }
    func select(_ plant: Species) { clock.select(plant); save() }
    func replant() {
        let species = garden.selected
        guard canSave, garden.canReplant(species) else { return }
        clock.replant(species)
        save()
    }
    func selectPlanter(_ planter: Planter) { clock.selectPlanter(planter); save() }
    func place(_ plant: Species, in planter: Planter, variant: PlantVariant? = nil) -> Bool {
        guard canSave, clock.place(plant, in: planter, variant: variant) else { return false }
        save()
        return storageMessage == nil
    }
    func addDisplay(_ plant: Species, variant: PlantVariant, in planter: Planter) -> Bool {
        guard canSave, clock.addDisplay(plant, variant: variant, in: planter) else { return false }
        save()
        return storageMessage == nil
    }
    func moveDisplay(_ id: UUID, to origin: CGPoint) {
        guard garden.displays.first(where: { $0.id == id })?.origin != origin else { return }
        clock.moveDisplay(id, to: origin)
        save()
    }
    func removeDisplay(_ id: UUID) { clock.removeDisplay(id); save() }
    func promoteDisplay(_ id: UUID) {
        if clock.promoteDisplay(id) { save() }
    }

    func customizeCard(_ plant: Species, details: CardPersonalization) {
        guard canSave, garden.collection.contains(plant) else { return }
        clock.customizeCard(plant, details: details)
        save()
    }
    func meet(_ visitor: GardenVisitor) {
        guard canSave, garden.date(for: visitor) == nil else { return }
        clock.meet(visitor)
        save()
    }
    func discover(_ secret: GardenSecret) {
        guard canSave, garden.date(for: secret) == nil, clock.discover(secret) else { return }
        save()
    }

    func exportBackup(to url: URL) throws {
        guard canSave else { throw CocoaError(.fileReadCorruptFile) }
        if clock.running { tick() }
        try GardenFile(url: url).save(garden)
    }

    /// Preserve an exact, resumable checkpoint even when importing during a running session.
    func restoreBackup(_ replacement: Garden) throws -> URL? {
        let archive = file.url.deletingLastPathComponent().appendingPathComponent("Backups")
            .appendingPathComponent("before-import-" + UUID().uuidString + ".json")
        let needsArchive = FileManager.default.fileExists(atPath: file.url.path) || garden != Garden()
        if needsArchive {
            if canSave {
                var old = clock
                old.pause(at: now)
                try GardenFile(url: archive).save(old.garden)
            } else {
                try FileManager.default.createDirectory(at: archive.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: file.url, to: archive)
            }
        }
        try file.save(replacement)
        pendingMilestones.removeAll()
        canSave = true
        storageMessage = nil
        knownMutations = Set(replacement.collection.filter { replacement.canUse(.mutation, for: $0) })
        clock = GardenClock(replacement)
        drive()
        return needsArchive ? archive : nil
    }
    func sleep() { save(clock.sleep(at: now)); drive() }
    func wake() { clock.wake(at: now); drive() }
    func shutdown() { save(clock.pause(at: now)); drive() }
    #if DEBUG
    func accelerate() {
        let milestones = clock.toggleAcceleration(at: now)
        if !milestones.isEmpty { save(milestones) }
    }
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
    let progressDisplay: ProgressDisplayPreferences
    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.scaleSettings = PlantScaleSettings(defaults: defaults)
        self.progressDisplay = ProgressDisplayPreferences(defaults: defaults)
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
