import Foundation
import GrowthCore

struct PlanterGlintFrame: Equatable {
    let planter: Planter
    let progress: Double
}

/// One pass per entry. Leaving during a pass lets it finish instead of cutting
/// it short, and re-entering mid-pass never restarts it.
struct PlanterHover {
    private var overPot = false
    private var pass: (start: TimeInterval, duration: TimeInterval)?
    var isPlaying: Bool { pass != nil }

    static func duration(for planter: Planter) -> TimeInterval {
        switch planter {
        case .terracotta: return 0
        case .porcelain: return 0.70
        case .moon: return 1.05
        case .willow: return 1.10
        case .koi: return 1.18
        case .lantern: return 1.25
        case .aurora: return 1.35
        case .horizon: return 1.80
        }
    }

    mutating func updatePointer(overPot inside: Bool, planter: Planter, at now: TimeInterval, reduceMotion: Bool) {
        let entered = inside && !overPot
        overPot = inside
        let duration = Self.duration(for: planter)
        guard !reduceMotion, duration > 0 else {
            pass = nil
            return
        }
        guard entered else { return }
        if let pass, now < pass.start + pass.duration { return }
        pass = (now, duration)
    }

    mutating func progress(at now: TimeInterval) -> Double? {
        guard let pass else { return nil }
        guard now < pass.start + pass.duration else {
            self.pass = nil
            return nil
        }
        return max(0, (now - pass.start) / pass.duration)
    }

    mutating func reset(overPot: Bool) {
        self.overPot = overPot
        pass = nil
    }
}
