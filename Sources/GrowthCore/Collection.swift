import Foundation
import CoreGraphics

public enum PlantVariant: String, CaseIterable, Codable, Identifiable {
    case original, second, fourth, mutation
    public var id: Self { self }

    public var requiredMaturities: Int {
        switch self {
        case .original: return 0
        case .second: return 2
        case .fourth: return 4
        case .mutation: return 6 // Guaranteed by this maturity. A lucky roll can unlock it earlier.
        }
    }
}

/// A mature specimen on display, independent of the one running the timer.
public struct DisplaySpecimen: Codable, Identifiable, Equatable {
    public let id: UUID
    public let species: Species
    public let variant: PlantVariant
    public let planter: Planter
    public var origin: CGPoint?

    init(species: Species, variant: PlantVariant, planter: Planter) {
        id = UUID()
        self.species = species
        self.variant = variant
        self.planter = planter
    }
}
