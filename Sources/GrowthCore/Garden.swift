import Foundation

public enum Species: String, Codable, CaseIterable, Identifiable {
    case pothos, cactus, sunflower, strawberry, fern, pea, tulip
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
        }
    }
    public var successor: Self? {
        Self.allCases.drop { $0 != self }.dropFirst().first
    }
    public var predecessor: Self? {
        Self.allCases.prefix { $0 != self }.last
    }
}

public enum Planter: String, Codable, CaseIterable, Identifiable {
    case terracotta, porcelain, moon
    public var id: Self { self }
    public var name: String {
        switch self {
        case .terracotta: return "赤陶芽纹盆"
        case .porcelain: return "青花莲纹盂"
        case .moon: return "月夜星足盆"
        }
    }
    public var unlockMinutes: Int {
        switch self {
        case .terracotta: return 0
        case .porcelain: return 30
        case .moon: return 120
        }
    }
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
}

public struct Garden: Codable, Equatable {
    public private(set) var version = 1
    public fileprivate(set) var selected = Species.pothos
    public fileprivate(set) var unlocked: Set<Species> = [.pothos]
    public fileprivate(set) var collection: Set<Species> = []
    public fileprivate(set) var growth: [Species: TimeInterval] = [:]
    public fileprivate(set) var active: Session?
    public fileprivate(set) var history: [Session] = []
    // Version 1 saves made before interchangeable pots have no selection.
    fileprivate var selectedPlanter: Planter?
    public var planter: Planter { selectedPlanter ?? .terracotta }

    public init() {}

    public func progress(of plant: Species) -> Double {
        if collection.contains(plant) { return 1 }
        return min(1, max(0, growth[plant, default: 0] / GrowthConfig.cycle(plant)))
    }

    fileprivate mutating func restoreUnlocks() {
        unlocked.formUnion(collection.compactMap(\.successor))
    }

    fileprivate mutating func recordMaturity(of plant: Species) {
        guard progress(of: plant) >= 1, collection.insert(plant).inserted else { return }
        if let next = plant.successor { unlocked.insert(next) }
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
        finishedSeconds = garden.history.reduce(0) { $0 + $1.elapsed }
    }
    public var running: Bool { anchor != nil }
    public var focusSeconds: TimeInterval { finishedSeconds + (garden.active?.elapsed ?? 0) }

    public func canUse(_ planter: Planter) -> Bool {
        focusSeconds >= Double(planter.unlockMinutes * 60)
    }

    public mutating func selectPlanter(_ planter: Planter) {
        guard canUse(planter) else { return }
        garden.selectedPlanter = planter
    }

    public mutating func select(_ plant: Species) {
        guard garden.active == nil, garden.unlocked.contains(plant) else { return }
        garden.selected = plant
    }

    public mutating func start(at now: TimeInterval, date: Date = Date()) {
        guard garden.active == nil else { return }
        garden.active = Session(id: UUID(), plant: garden.selected, started: date)
        anchor = now
    }

    public mutating func advance(to now: TimeInterval) {
        guard let last = anchor, now > last, let plant = garden.active?.plant else { return }
        let seconds = now - last
        anchor = now
        garden.active?.elapsed += seconds
        var credit = seconds
        #if DEBUG
        if accelerated { credit *= GrowthConfig.acceleratedRate }
        #endif
        garden.growth[plant, default: 0] += credit
        garden.recordMaturity(of: plant)
    }

    public mutating func pause(at now: TimeInterval) {
        advance(to: now)
        anchor = nil
        resumeOnWake = false
    }

    public mutating func resume(at now: TimeInterval) {
        guard garden.active != nil, !running else { return }
        anchor = now
    }

    public mutating func finish(at now: TimeInterval, date: Date = Date()) {
        pause(at: now)
        guard var completed = garden.active else { return }
        completed.finished = date
        garden.history.append(completed)
        finishedSeconds += completed.elapsed
        garden.active = nil
    }

    public mutating func sleep(at now: TimeInterval) {
        guard running else { return }
        pause(at: now)
        resumeOnWake = true
    }

    public mutating func wake(at now: TimeInterval) {
        guard resumeOnWake else { return }
        resumeOnWake = false
        resume(at: now)
    }

    #if DEBUG
    public mutating func toggleAcceleration(at now: TimeInterval) {
        advance(to: now)
        accelerated.toggle()
    }
    #endif
}

public struct GardenFile {
    public let url: URL
    public init(url: URL) { self.url = url }

    public func load() throws -> Garden {
        guard FileManager.default.fileExists(atPath: url.path) else { return Garden() }
        var garden = try JSONDecoder().decode(Garden.self, from: Data(contentsOf: url))
        guard garden.version == 1 else { throw CocoaError(.fileReadUnknown) }
        // A collected plant can acquire a new successor in a later release.
        garden.restoreUnlocks()
        // Re-evaluate saved growth when a configured cycle becomes shorter.
        for plant in Species.allCases where garden.unlocked.contains(plant) {
            garden.recordMaturity(of: plant)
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
