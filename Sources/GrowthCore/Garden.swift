import Foundation
import CoreGraphics

public enum Species: String, Codable, CaseIterable, Identifiable {
    case pothos, cactus, sunflower, strawberry, fern, pea, tulip
    case lastTram, moonDig, lilyOfTheValley, nightBloom
    public var id: Self { self }
    public var name: String {
        switch self {
        case .pothos: return "绿萝"
        case .cactus: return "仙人掌"
        case .sunflower: return "向日葵"
        case .strawberry: return "草莓"
        case .fern: return "蕨类"
        case .pea: return "豌豆"
        case .tulip: return "郁金香"
        case .lastTram: return "盆栽末班车"
        case .moonDig: return "月面考古盆"
        case .lilyOfTheValley: return "铃兰"
        case .nightBloom: return "昙花"
        }
    }
    public var isDiorama: Bool { self == .lastTram || self == .moonDig }

    public var successor: Self? {
        Self.allCases.drop { $0 != self }.dropFirst().first
    }
    public var predecessor: Self? {
        Self.allCases.prefix { $0 != self }.last
    }
}

public enum Planter: String, Codable, CaseIterable, Identifiable {
    case terracotta, porcelain, moon, willow, koi, lantern, aurora, horizon
    public var id: Self { self }
    public var name: String {
        switch self {
        case .terracotta: return "赤陶芽纹盆"
        case .porcelain: return "青花莲纹盂"
        case .moon: return "月夜星足盆"
        case .willow: return "麦穗藤编篮"
        case .koi: return "锦鲤青池钵"
        case .lantern: return "琥珀铜灯盆"
        case .aurora: return "极光切晶盆"
        case .horizon: return "事件视界盆"
        }
    }
    public var unlockMinutes: Int {
        switch self {
        case .terracotta: return 0
        case .porcelain: return 30
        case .moon: return 120
        case .willow: return 240
        case .koi: return 360
        case .lantern: return 600
        case .aurora: return 900
        case .horizon: return 1440
        }
    }
    fileprivate var unlockSeconds: TimeInterval { TimeInterval(unlockMinutes * 60) }
}

public enum GardenMilestone: Equatable {
    case plantMatured(Species)
    case seedUnlocked(Species)
    case planterUnlocked(Planter)
}

public enum GrowthConfig {
    public static func cycle(_ species: Species) -> TimeInterval {
        switch species {
        case .pothos: return 60 * 60
        case .cactus: return 120 * 60
        case .sunflower: return 180 * 60
        case .strawberry, .fern: return 90 * 60
        case .pea: return 120 * 60
        case .tulip: return 60 * 60
        case .lastTram: return 90 * 60
        case .moonDig: return 120 * 60
        case .lilyOfTheValley: return 75 * 60
        case .nightBloom: return 150 * 60
        }
    }
    public static let checkpointInterval: TimeInterval = 5
    #if DEBUG
    public static let acceleratedRate: Double = 120
    #endif
}

public struct Session: Codable, Equatable, Identifiable {
    public let id: UUID
    public let plant: Species
    public let started: Date
    public fileprivate(set) var elapsed: TimeInterval = 0
    public fileprivate(set) var finished: Date?
    // Local calendar dates at the time of focus survive travel and backup transfers.
    public private(set) var dailyFocus: [String: TimeInterval]?

    mutating func recordFocus(_ seconds: TimeInterval, ending date: Date, calendar: Calendar = FocusDates.local) {
        guard seconds.isFinite, seconds > 0 else { return }
        elapsed += seconds
        if dailyFocus == nil { dailyFocus = [:] }
        var cursor = date.addingTimeInterval(-seconds)
        var remaining = seconds
        while remaining > 0 {
            let key = FocusDates.key(for: cursor, calendar: calendar)
            guard let midnight = calendar.dateInterval(of: .day, for: cursor)?.end,
                  midnight > cursor, midnight < date else {
                dailyFocus?[key, default: 0] += remaining
                break
            }
            let amount = min(remaining, midnight.timeIntervalSince(cursor))
            dailyFocus?[key, default: 0] += amount
            remaining -= amount
            cursor = midnight
        }
    }
}

public struct PlantKeepsake: Equatable {
    public let species: Species
    public let firstPlantedAt: Date?
    public let maturedAt: Date?
    public let growthCount: Int
}

private struct KeepsakeRecord: Codable, Equatable {
    let firstPlantedAt: Date?
    let maturedAt: Date?
    // An old collection entry certifies one maturity even without a session history.
    var growthCount: Int?
    // Snapshot of lifetime growth at an explicit replant; nil after the seed matures.
    var growthAtReplanting: TimeInterval?
}

public struct Garden: Codable, Equatable {
    public private(set) var version = 1
    public fileprivate(set) var selected = Species.pothos
    public fileprivate(set) var unlocked: Set<Species> = [.pothos]
    public fileprivate(set) var collection: Set<Species> = []
    public fileprivate(set) var growth: [Species: TimeInterval] = [:]
    fileprivate var selectedVariants: [Species: PlantVariant]?
    fileprivate var displaySpecimens: [DisplaySpecimen]?
    public fileprivate(set) var cardDetails: [Species: CardPersonalization]?
    public fileprivate(set) var discoveryDates: [String: Date]?
    public var displays: [DisplaySpecimen] { displaySpecimens ?? [] }

    public func canUse(_ variant: PlantVariant, for species: Species) -> Bool {
        guard unlocked.contains(species) else { return false }
        return growthCount(for: species) >= variant.requiredMaturities ||
            (variant == .mutation && collection.contains(species) && discoveryDates?["mutation." + species.rawValue] != nil)
    }

    fileprivate mutating func discover(_ key: String, at date: Date) {
        if discoveryDates == nil { discoveryDates = [:] }
        if discoveryDates?[key] == nil { discoveryDates?[key] = date }
    }

    public func variant(for species: Species) -> PlantVariant {
        guard let value = selectedVariants?[species], canUse(value, for: species) else { return .original }
        return value
    }
    public fileprivate(set) var active: Session?
    public fileprivate(set) var history: [Session] = []
    // Version 1 saves made before interchangeable pots have no selection.
    fileprivate var selectedPlanter: Planter?
    private var keepsakeDates: [Species: KeepsakeRecord]?
    public var planter: Planter { selectedPlanter ?? .terracotta }

    public init() {}

    public func progress(of plant: Species) -> Double {
        guard let elapsed = growingSeconds(for: plant) else { return 1 }
        return min(1, max(0, elapsed / GrowthConfig.cycle(plant)))
    }

    fileprivate func growingSeconds(for plant: Species) -> TimeInterval? {
        let lifetime = growth[plant, default: 0]
        if let baseline = keepsakeDates?[plant]?.growthAtReplanting { return lifetime - baseline }
        return collection.contains(plant) ? nil : lifetime
    }

    public func growthCount(for plant: Species) -> Int {
        keepsakeDates?[plant]?.growthCount ?? (collection.contains(plant) ? 1 : 0)
    }

    fileprivate var hasValidCollectionRecords: Bool {
        guard Set(displays.map(\.id)).count == displays.count else { return false }
        for (plant, record) in keepsakeDates ?? [:] {
            guard collection.contains(plant), (1..<Int.max).contains(growthCount(for: plant)) else { return false }
            if let baseline = record.growthAtReplanting, !(0...max(0, growth[plant, default: 0])).contains(baseline) {
                return false
            }
        }
        return true
    }

    public func canReplant(_ plant: Species) -> Bool {
        active == nil && collection.contains(plant) && keepsakeDates?[plant]?.growthAtReplanting == nil
    }

    fileprivate mutating func replant(_ plant: Species) {
        guard canReplant(plant) else { return }
        keepsakeDates?[plant]?.growthAtReplanting = growth[plant, default: 0]
        selected = plant
    }

    private func firstSessionStart(for plant: Species) -> Date? {
        history.first(where: { $0.plant == plant })?.started ?? (active?.plant == plant ? active?.started : nil)
    }

    public func keepsake(for plant: Species) -> PlantKeepsake? {
        guard collection.contains(plant) else { return nil }
        let dates = keepsakeDates?[plant] ?? KeepsakeRecord(firstPlantedAt: firstSessionStart(for: plant), maturedAt: nil)
        return PlantKeepsake(species: plant, firstPlantedAt: dates.firstPlantedAt,
                            maturedAt: dates.maturedAt, growthCount: growthCount(for: plant))
    }

    fileprivate mutating func restoreKeepsakeDates() {
        // Freeze what the old save actually knows before any new session starts.
        for plant in collection where keepsakeDates?[plant] == nil {
            saveKeepsakeDates(for: plant, maturedAt: nil)
        }
    }

    private mutating func saveKeepsakeDates(for plant: Species, maturedAt: Date?) {
        let dates = KeepsakeRecord(firstPlantedAt: firstSessionStart(for: plant), maturedAt: maturedAt, growthCount: 1)
        if keepsakeDates == nil { keepsakeDates = [:] }
        keepsakeDates?[plant] = dates
    }

    fileprivate mutating func restoreUnlocks() {
        unlocked.formUnion(collection.compactMap(\.successor))
    }

    @discardableResult
    fileprivate mutating func recordMaturity(of plant: Species, at date: Date? = nil) -> [GardenMilestone] {
        guard let elapsed = growingSeconds(for: plant), elapsed >= GrowthConfig.cycle(plant) else { return [] }
        if !collection.insert(plant).inserted {
            let count = growthCount(for: plant)
            keepsakeDates?[plant]?.growthCount = count + 1
            keepsakeDates?[plant]?.growthAtReplanting = nil
            return [.plantMatured(plant)]
        }
        saveKeepsakeDates(for: plant, maturedAt: date)
        var milestones: [GardenMilestone] = [.plantMatured(plant)]
        if let next = plant.successor, unlocked.insert(next).inserted {
            milestones.append(.seedUnlocked(next))
        }
        return milestones
    }
}

/// Only the garden is persisted. The running clock is process-local, so loading
/// an unfinished session always restores its exact checkpoint in a paused state.
public struct GardenClock {
    public private(set) var garden: Garden
    private var anchor: TimeInterval?
    private var resumeOnWake = false
    private var finishedSeconds: TimeInterval
    #if DEBUG
    public private(set) var accelerated = false
    #endif

    public init(_ garden: Garden = Garden()) {
        self.garden = garden
        self.garden.restoreKeepsakeDates()
        finishedSeconds = garden.history.reduce(0) { $0 + $1.elapsed }
    }
    public var running: Bool { anchor != nil }
    public var focusSeconds: TimeInterval { finishedSeconds + (garden.active?.elapsed ?? 0) }

    public mutating func customizeCard(_ plant: Species, details: CardPersonalization) {
        guard garden.collection.contains(plant) else { return }
        if garden.cardDetails == nil { garden.cardDetails = [:] }
        garden.cardDetails?[plant] = details
    }

    public mutating func meet(_ visitor: GardenVisitor, at date: Date = Date()) {
        garden.discover("visitor." + visitor.rawValue, at: date)
    }

    @discardableResult
    public mutating func discover(_ secret: GardenSecret, at date: Date = Date()) -> Bool {
        guard garden.activeSecrets.contains(secret) else { return false }
        garden.discover("secret." + secret.rawValue, at: date)
        return true
    }

    public func canUse(_ planter: Planter) -> Bool {
        focusSeconds >= planter.unlockSeconds
    }

    public func canPlace(_ plant: Species, in planter: Planter) -> Bool {
        garden.unlocked.contains(plant) && canUse(planter) && (garden.active == nil || garden.active?.plant == plant)
    }

    @discardableResult
    public mutating func place(_ plant: Species, in planter: Planter, variant: PlantVariant? = nil) -> Bool {
        let chosen = variant ?? garden.variant(for: plant)
        guard canPlace(plant, in: planter), garden.canUse(chosen, for: plant) else { return false }
        if garden.selectedVariants == nil { garden.selectedVariants = [:] }
        garden.selectedVariants?[plant] = chosen
        garden.selected = plant
        garden.selectedPlanter = planter
        return true
    }

    public mutating func selectPlanter(_ planter: Planter) {
        guard canUse(planter) else { return }
        garden.selectedPlanter = planter
    }

    public mutating func select(_ plant: Species) {
        guard garden.active == nil, garden.unlocked.contains(plant) else { return }
        garden.selected = plant
    }

    @discardableResult
    public mutating func addDisplay(_ plant: Species, variant: PlantVariant, in planter: Planter) -> Bool {
        guard garden.collection.contains(plant), garden.canUse(variant, for: plant), canUse(planter),
              !garden.displays.contains(where: {
                  $0.species == plant && $0.variant == variant && $0.planter == planter
              }) else { return false }
        if garden.displaySpecimens == nil { garden.displaySpecimens = [] }
        garden.displaySpecimens?.append(DisplaySpecimen(species: plant, variant: variant, planter: planter))
        return true
    }

    public mutating func moveDisplay(_ id: UUID, to origin: CGPoint) {
        guard origin.x.isFinite, origin.y.isFinite,
              let index = garden.displays.firstIndex(where: { $0.id == id }) else { return }
        garden.displaySpecimens?[index].origin = origin
    }

    public mutating func removeDisplay(_ id: UUID) {
        garden.displaySpecimens?.removeAll { $0.id == id }
    }

    @discardableResult
    public mutating func promoteDisplay(_ id: UUID) -> Bool {
        guard garden.active == nil, let item = garden.displays.first(where: { $0.id == id }) else { return false }
        let old = garden.selected
        let oldVariant = garden.variant(for: old)
        let oldPot = garden.planter
        guard place(item.species, in: item.planter, variant: item.variant) else { return false }
        removeDisplay(id)
        if garden.progress(of: old) >= 1,
           old != item.species || oldVariant != item.variant || oldPot != item.planter,
           addDisplay(old, variant: oldVariant, in: oldPot), let position = item.origin, let newItem = garden.displays.last {
            moveDisplay(newItem.id, to: position)
        }
        return true
    }

    public mutating func replant(_ plant: Species) {
        garden.replant(plant)
    }

    public mutating func start(at now: TimeInterval, date: Date = Date()) {
        guard garden.active == nil else { return }
        garden.active = Session(id: UUID(), plant: garden.selected, started: date)
        anchor = now
    }

    @discardableResult
    public mutating func advance(to now: TimeInterval, date: Date = Date()) -> [GardenMilestone] {
        guard let last = anchor, now > last, let plant = garden.active?.plant else { return [] }
        let previousFocus = focusSeconds
        let seconds = now - last
        anchor = now
        garden.active?.recordFocus(seconds, ending: date)
        #if DEBUG
        let rate = accelerated ? GrowthConfig.acceleratedRate : 1
        #else
        let rate = 1.0
        #endif
        garden.growth[plant, default: 0] += seconds * rate
        var milestones = [GardenMilestone]()
        if let growth = garden.growingSeconds(for: plant), growth >= GrowthConfig.cycle(plant) {
            // A delayed tick can straddle midnight. Date the actual crossing within this running interval.
            let overshoot = min(seconds, (growth - GrowthConfig.cycle(plant)) / rate)
            let crossed = date.addingTimeInterval(-overshoot)
            let hadMutation = garden.canUse(.mutation, for: plant)
            milestones = garden.recordMaturity(of: plant, at: crossed)
            // The session UUID is randomly generated when timing starts and survives a restart.
            // A delayed checkpoint, pause or reload cannot reroll a completed maturity.
            if !hadMutation, let session = garden.active,
               MutationDraw.wins(count: garden.growthCount(for: plant), ticket: session.id.uuid.0) {
                garden.discover("mutation." + plant.rawValue, at: crossed)
            }
        }
        for planter in Planter.allCases where previousFocus < planter.unlockSeconds && canUse(planter) {
            milestones.append(.planterUnlocked(planter))
        }
        return milestones
    }

    @discardableResult
    public mutating func pause(at now: TimeInterval, date: Date = Date()) -> [GardenMilestone] {
        let milestones = advance(to: now, date: date)
        anchor = nil
        resumeOnWake = false
        return milestones
    }

    public mutating func resume(at now: TimeInterval) {
        guard garden.active != nil, !running else { return }
        anchor = now
    }

    @discardableResult
    public mutating func finish(at now: TimeInterval, date: Date = Date()) -> [GardenMilestone] {
        let milestones = pause(at: now, date: date)
        guard var completed = garden.active else { return milestones }
        completed.finished = date
        garden.history.append(completed)
        finishedSeconds += completed.elapsed
        garden.active = nil
        return milestones
    }

    @discardableResult
    public mutating func sleep(at now: TimeInterval, date: Date = Date()) -> [GardenMilestone] {
        guard running else { return [] }
        let milestones = pause(at: now, date: date)
        resumeOnWake = true
        return milestones
    }

    public mutating func wake(at now: TimeInterval) {
        guard resumeOnWake else { return }
        resumeOnWake = false
        resume(at: now)
    }

    #if DEBUG
    @discardableResult
    public mutating func toggleAcceleration(at now: TimeInterval, date: Date = Date()) -> [GardenMilestone] {
        let milestones = advance(to: now, date: date)
        accelerated.toggle()
        return milestones
    }
    #endif
}

public struct GardenFile {
    public let url: URL
    public init(url: URL) { self.url = url }

    public func load() throws -> Garden {
        guard FileManager.default.fileExists(atPath: url.path) else { return Garden() }
        return try Self.decode(Data(contentsOf: url))
    }

    private static func decode(_ data: Data) throws -> Garden {
        var garden = try JSONDecoder().decode(Garden.self, from: data)
        guard garden.version == 1 else { throw CocoaError(.fileReadUnknown) }
        guard garden.hasValidCollectionRecords else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // A collected plant can acquire a new successor in a later release.
        garden.restoreUnlocks()
        garden.restoreKeepsakeDates()
        // Re-evaluate saved growth when a configured cycle becomes shorter.
        for plant in Species.allCases where garden.unlocked.contains(plant) {
            garden.recordMaturity(of: plant)
        }
        return garden
    }

    /// Read the same JSON as the local store, including legacy saves, before replacing anything.
    public static func readBackup(_ url: URL) throws -> Garden {
        let garden = try decode(Data(contentsOf: url))
        let clock = GardenClock(garden)
        let sessions = garden.history + [garden.active].compactMap { $0 }
        if let active = garden.active, active.plant != garden.selected || active.finished != nil {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard garden.unlocked.contains(.pothos), garden.unlocked.contains(garden.selected),
              garden.collection.isSubset(of: garden.unlocked), clock.canUse(garden.planter),
              (garden.cardDetails ?? [:]).keys.allSatisfy(garden.collection.contains),
              (garden.discoveryDates ?? [:]).allSatisfy({ garden.validDiscovery($0.key) && $0.value.timeIntervalSinceReferenceDate.isFinite }),
              sessions.allSatisfy({ $0.hasValidDailyFocus && garden.unlocked.contains($0.plant) }),
              Set(sessions.map(\.id)).count == sessions.count, clock.focusSeconds < Double(Int.max),
              garden.growth.values.allSatisfy({ $0.isFinite && $0 >= 0 }),
              (garden.selectedVariants ?? [:]).allSatisfy({ garden.canUse($1, for: $0) })
        else { throw CocoaError(.fileReadCorruptFile) }
        var combinations = Set<[String]>()
        for display in garden.displays {
            guard garden.collection.contains(display.species), garden.canUse(display.variant, for: display.species),
                  clock.canUse(display.planter),
                  combinations.insert([display.species.rawValue, display.variant.rawValue, display.planter.rawValue]).inserted
            else { throw CocoaError(.fileReadCorruptFile) }
        }
        return garden
    }

    public func save(_ garden: Garden) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(garden).write(to: url, options: .atomic)
    }
}

public func clockText(_ elapsed: Double) -> String {
    let total = Int(elapsed)
    if total >= 3600 {
        return String(format: "%02d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
    }
    return String(format: "%02d:%02d", total / 60, total % 60)
}
