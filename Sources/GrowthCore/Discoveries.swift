import Foundation

enum MutationDraw {
    // 32 equally likely byte values out of 256, with a per-species guarantee.
    static func wins(count: Int, ticket: UInt8) -> Bool {
        count > 0 && (count >= PlantVariant.mutation.requiredMaturities || ticket < 32)
    }
}

public extension Species {
    var mutationName: String {
        switch self {
        case .pothos: return "水晶绿萝"
        case .cactus: return "幽灵仙人掌"
        case .sunflower: return "日食之瞳"
        case .strawberry: return "糖霜彗星"
        case .fern: return "孔雀翎"
        case .pea: return "星云豆荚"
        case .tulip: return "极光杯"
        case .lastTram: return "故障列车"
        case .moonDig: return "赤星遗迹"
        case .lilyOfTheValley: return "琥珀风铃"
        case .nightBloom: return "月蚀红莲"
        }
    }
}

public extension Garden {
    func date(for visitor: GardenVisitor) -> Date? { discoveryDates?["visitor." + visitor.rawValue] }
    func date(for secret: GardenSecret) -> Date? { discoveryDates?["secret." + secret.rawValue] }
    func mutationDate(for plant: Species) -> Date? { discoveryDates?["mutation." + plant.rawValue] }

    var activeSecrets: Set<GardenSecret> {
        var result = Set(displays.compactMap { GardenSecret.match($0.species, $0.variant, $0.planter) })
        if progress(of: selected) >= 1, let match = GardenSecret.match(selected, variant(for: selected), planter) {
            result.insert(match)
        }
        return result
    }

    internal func validDiscovery(_ key: String) -> Bool {
        let parts = key.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let id = String(parts[1])
        switch parts[0] {
        case "visitor": return GardenVisitor(rawValue: id) != nil
        case "mutation": return Species(rawValue: id).map(collection.contains) ?? false
        case "secret":
            guard let secret = GardenSecret(rawValue: id) else { return false }
            return collection.contains(secret.species) && canUse(secret.variant, for: secret.species)
        default: return false
        }
    }
}

/// Derived from saved records, so upgrading or importing an old garden never resets a medal.
public enum GardenMedal: String, CaseIterable, Identifiable {
    case sprout, owl, hour, century, keeper, florist, master, mutation, host, detective
    public var id: Self { self }
    public var name: String {
        switch self {
        case .sprout: return "初次相遇"
        case .owl: return "凌晨的园丁"
        case .hour: return "心无旁骛"
        case .century: return "百小时培育家"
        case .keeper: return "陶艺鉴赏家"
        case .florist: return "全图鉴收藏家"
        case .master: return "星辉园丁"
        case .mutation: return "罕见的种子"
        case .host: return "好客的邻居"
        case .detective: return "花园侦探"
        }
    }
    public var goal: String {
        switch self {
        case .sprout: return "第一次养成"
        case .owl: return "凌晨 0–5 点间开始一次有效专注"
        case .hour: return "单次有效专注满 1 小时"
        case .century: return "累计专注满 100 小时"
        case .keeper: return "集齐全部花盆"
        case .florist: return "养成全部 11 种收藏"
        case .master: return "同种收藏养成 4 次"
        case .mutation: return "发现一种隐藏变异"
        case .host: return "见过全部 5 位访客"
        case .detective: return "发现全部 6 个组合彩蛋"
        }
    }
}

public struct MedalProgress: Equatable {
    public let earned: Set<GardenMedal>
    public let fractions: [GardenMedal: Double]

    public init(_ clock: GardenClock, calendar: Calendar = .current) {
        let garden = clock.garden
        var longest = 0.0, owl = false
        func inspect(_ session: Session) {
            longest = max(longest, session.elapsed)
            if !owl && session.elapsed > 0 && calendar.component(.hour, from: session.started) < 5 { owl = true }
        }
        garden.history.forEach(inspect)
        if let active = garden.active { inspect(active) }
        let counts: [GardenMedal: Double] = [
            .sprout: garden.collection.isEmpty ? 0 : 1,
            .owl: owl ? 1 : 0, .hour: longest / 3600, .century: clock.focusSeconds / 360000,
            .keeper: Double(Planter.allCases.filter(clock.canUse).count) / Double(Planter.allCases.count),
            .florist: Double(garden.collection.count) / Double(Species.allCases.count),
            .master: Double(garden.collection.map { garden.growthCount(for: $0) }.max() ?? 0) / 4,
            .mutation: garden.collection.contains { garden.canUse(.mutation, for: $0) } ? 1 : 0,
            .host: Double(GardenVisitor.allCases.filter { garden.date(for: $0) != nil }.count) / Double(GardenVisitor.allCases.count),
            .detective: Double(GardenSecret.allCases.filter { garden.date(for: $0) != nil }.count) / Double(GardenSecret.allCases.count)
        ]
        fractions = counts.mapValues { min(1, max(0, $0)) }
        earned = Set(counts.compactMap { $0.value >= 1 ? $0.key : nil })
    }
}
