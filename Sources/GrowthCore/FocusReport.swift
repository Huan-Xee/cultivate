import Foundation

public enum ReportPeriod: String, CaseIterable, Identifiable {
    case week, month
    public var id: Self { self }
    public var title: String { self == .week ? "周报" : "月报" }

    /// The local week runs Monday through Sunday, independent of system locale.
    public func interval(containing date: Date, calendar: Calendar = FocusDates.local) -> DateInterval {
        var calendar = calendar
        calendar.firstWeekday = 2
        let unit: Calendar.Component = self == .week ? .weekOfYear : .month
        return calendar.dateInterval(of: unit, for: date) ?? DateInterval(start: date, duration: 0)
    }
}

public struct FocusReportArchive {
    fileprivate let history: FocusHistory
    fileprivate var potDays = [Planter: String]()
    private var elapsed: TimeInterval = 0

    public init(sessions: [Session], calendar: Calendar = FocusDates.local) {
        history = FocusHistory(sessions, calendar: calendar)
        for session in sessions { recordPots(in: session) }
    }

    fileprivate mutating func recordPots(in session: Session) {
        let end = elapsed + session.elapsed
        defer { elapsed = end }
        // Only a known local day can date an unlock. Older focus still counts toward
        // a later threshold, even when the day it was earned is unknown.
        guard let timed = session.dailyFocus else { return }
        var accumulated = max(elapsed, end - timed.values.reduce(0, +))
        for day in timed.keys.sorted() {
            let next = accumulated + timed[day, default: 0]
            for pot in Planter.allCases where pot.unlockMinutes > 0 {
                let threshold = TimeInterval(pot.unlockMinutes * 60)
                if accumulated < threshold && next >= threshold { potDays[pot] = day }
            }
            accumulated = next
        }
    }
}

public struct FocusReport {
    public struct Day: Identifiable {
        public let date: Date
        public let key: String
        public let seconds: TimeInterval
        public var id: String { key }
    }

    public struct Discoveries {
        public let plants: [Species]
        public let pots: [Planter]
        public let visitors: [GardenVisitor]
        public let secrets: [GardenSecret]
        public let mutations: [Species]
        public var count: Int { plants.count + pots.count + visitors.count + secrets.count + mutations.count }

        fileprivate init(garden: Garden, interval: DateInterval, potDays: [Planter: String], keys: Set<String>) {
            func included(_ date: Date?) -> Bool {
                guard let date else { return false }
                return interval.start <= date && date < interval.end
            }
            plants = Species.allCases.filter { included(garden.keepsake(for: $0)?.maturedAt) }
            pots = Planter.allCases.filter { potDays[$0].map(keys.contains) ?? false }
            visitors = GardenVisitor.allCases.filter { included(garden.date(for: $0)) }
            secrets = GardenSecret.allCases.filter { included(garden.date(for: $0)) }
            mutations = Species.allCases.filter { included(garden.mutationDate(for: $0)) }
        }
    }

    public let period: ReportPeriod
    public let interval: DateInterval
    public let days: [Day]
    public let seconds: TimeInterval
    public let previousSeconds: TimeInterval
    public let bestDay: Day?
    public let favorite: Species?
    public let favoriteSeconds: TimeInterval
    public let discoveries: Discoveries
    public let includesLegacyFocus: Bool
    public var activeDays: Int { days.filter { $0.seconds > 0 }.count }

    public init(garden: Garden, period: ReportPeriod, date: Date, calendar: Calendar = FocusDates.local,
                archive: FocusReportArchive? = nil) {
        var index = archive ?? FocusReportArchive(sessions: garden.history, calendar: calendar)
        let live = FocusHistory(garden.active.map { [$0] } ?? [], calendar: calendar)
        if let active = garden.active { index.recordPots(in: active) }
        self.period = period
        let interval = period.interval(containing: date, calendar: calendar)
        self.interval = interval
        let previous = period.interval(containing: interval.start.addingTimeInterval(-1), calendar: calendar)
        var totals = FocusDay()
        var previousTotals = FocusDay()
        func samples(_ range: DateInterval, totals: inout FocusDay) -> [Day] {
            let count = calendar.dateComponents([.day], from: range.start, to: range.end).day ?? 0
            return (0..<max(count, 0)).compactMap { offset in
                guard let date = calendar.date(byAdding: .day, value: offset, to: range.start) else { return nil }
                let key = FocusDates.key(for: date, calendar: calendar)
                var day = index.history.days[key] ?? FocusDay()
                if let current = live.days[key] { day.merge(current) }
                totals.merge(day)
                return Day(date: date, key: key, seconds: day.seconds)
            }
        }
        let days = samples(interval, totals: &totals)
        _ = samples(previous, totals: &previousTotals)
        self.days = days
        seconds = totals.seconds
        previousSeconds = previousTotals.seconds
        includesLegacyFocus = totals.includesLegacyFocus || previousTotals.includesLegacyFocus
        bestDay = days.filter { $0.seconds > 0 }.max { $0.seconds < $1.seconds }
        // A tie uses catalog order, so reopening the same report is deterministic.
        favorite = Species.allCases.filter { totals.byPlant[$0] != nil }.max {
            totals.byPlant[$0, default: 0] < totals.byPlant[$1, default: 0]
        }
        favoriteSeconds = favorite.flatMap { totals.byPlant[$0] } ?? 0
        discoveries = Discoveries(garden: garden, interval: interval, potDays: index.potDays, keys: Set(days.map(\.key)))
    }
}
