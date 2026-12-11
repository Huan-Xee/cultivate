import Foundation

public enum FocusDates {
    public static var local: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    public static func key(for date: Date, calendar: Calendar = local) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func isValid(_ key: String) -> Bool {
        let parts = key.split(separator: "-")
        guard key.utf8.count == 10, parts.count == 3, let year = Int(parts[0]),
              let month = Int(parts[1]), let day = Int(parts[2]),
              (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else { return false }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = .gmt
        let partsOfDate = DateComponents(year: year, month: month, day: day)
        guard let date = gregorian.date(from: partsOfDate) else { return false }
        return Self.key(for: date, calendar: gregorian) == key
    }
}

extension Session {
    public var hasValidDailyFocus: Bool {
        guard elapsed.isFinite, elapsed >= 0 else { return false }
        guard let dailyFocus else { return true }
        guard dailyFocus.allSatisfy({ FocusDates.isValid($0.key) && $0.value.isFinite && $0.value >= 0 }) else {
            return false
        }
        // A resumed session from an older version may have only a partial day breakdown.
        return dailyFocus.values.reduce(0, +) <= elapsed + 0.000001
    }
}

public struct FocusDay: Equatable {
    public private(set) var byPlant = [Species: TimeInterval]()
    public private(set) var includesLegacyFocus = false
    public var seconds: TimeInterval { byPlant.values.reduce(0, +) }
    public init() {}

    fileprivate mutating func add(_ seconds: TimeInterval, plant: Species, legacy: Bool = false) {
        guard seconds > 0 else { return }
        byPlant[plant, default: 0] += seconds
        includesLegacyFocus = includesLegacyFocus || legacy
    }

    public mutating func merge(_ other: FocusDay) {
        for (plant, seconds) in other.byPlant {
            add(seconds, plant: plant, legacy: other.includesLegacyFocus)
        }
    }
}

public struct FocusHistory: Equatable {
    public private(set) var days = [String: FocusDay]()

    public init(_ sessions: [Session] = [], calendar: Calendar = FocusDates.local) {
        for session in sessions where session.elapsed > 0 {
            var assigned = 0.0
            if let breakdown = session.dailyFocus {
                for (key, seconds) in breakdown where seconds > 0 {
                    days[key, default: FocusDay()].add(seconds, plant: session.plant)
                    assigned += seconds
                }
            }
            // Older saves lack pause boundaries. Keep their entire unallocated portion
            // on the start day, even if the same session later resumes on another day.
            let legacy = session.elapsed - assigned
            if assigned == 0 || legacy > 0.000001 {
                let key = FocusDates.key(for: session.started, calendar: calendar)
                days[key, default: FocusDay()].add(legacy, plant: session.plant, legacy: true)
            }
        }
    }
}
