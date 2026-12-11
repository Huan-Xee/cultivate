import SwiftUI
import GrowthCore

func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

private func ink(_ hex: UInt32) -> Color {
    Color(.sRGB, red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
          blue: Double(hex & 255) / 255, opacity: 1)
}

func ease(_ value: Double, _ start: Double, _ end: Double) -> Double {
    let t = min(1, max(0, (value - start) / (end - start)))
    return t * t * (3 - 2 * t)
}

/// Phase of a single tap response. Zero and one both produce the exact resting artwork.
struct SpecimenMotion {
    var phase: Double = 0
    var isMoving: Bool { phase > 0 && phase < 1 }
    var pulse: Double { isMoving ? pow(sin(.pi * phase), 2) : 0 }

    func sway(after delay: Double = 0) -> Double {
        guard isMoving, phase > delay else { return 0 }
        let t = (phase - delay) / (1 - delay)
        return sin(3 * .pi * t) * sin(.pi * t) * (1 - 0.55 * t)
    }
}

struct BotanicalDrawing {
    static let size = CGSize(width: 240, height: 264)
    static let planterViewport = CGRect(x: 54, y: 184, width: 132, height: 75)
    private struct Mark {
        let path: Path
        let color: Color
    }
    private var marks = [Mark]()
    private var foliage = 0..<0
    private(set) var motion = SpecimenMotion()

    init(_ species: Species, progress: Double, planter: Planter = .terracotta, tramLight: Double = 0,
         motion: SpecimenMotion = SpecimenMotion()) {
        if progress >= 1 { self.motion = motion }
        soil(planter)
        let start = marks.count
        grow(species, progress: progress, tramLight: tramLight)
        foliage = start..<marks.count
        body(planter)
    }

    init(plantOnly species: Species, progress: Double) {
        grow(species, progress: progress)
        foliage = 0..<marks.count
    }

    init(potOnly planter: Planter) {
        soil(planter)
        foliage = marks.count..<marks.count
        body(planter)
    }

    init(layer: (inout BotanicalDrawing) -> Void) { layer(&self) }

    /// Intersect the artwork itself so uncovered pixels share the desktop hit-test geometry.
    mutating func overlay(_ layer: BotanicalDrawing, transform: CGAffineTransform, through opening: Path? = nil) {
        for mark in layer.marks {
            let path = opening.map { mark.path.intersection($0) } ?? mark.path
            if !path.isEmpty { marks.append(Mark(path: path.applying(transform), color: mark.color)) }
        }
    }

    private mutating func grow(_ species: Species, progress: Double, tramLight: Double = 0) {
        let p = pow(min(1, max(0, progress)), 0.60)
        if !species.isDiorama { seed(p) }
        switch species {
        case .pothos: pothos(p)
        case .cactus: cactus(p)
        case .sunflower: sunflower(p)
        case .strawberry: strawberry(p)
        case .fern: fern(p)
        case .pea: pea(p)
        case .tulip: tulip(p)
        case .lastTram: lastTram(min(1, max(0, progress)), windowLight: tramLight)
        case .moonDig: moonDig(min(1, max(0, progress)))
        case .lilyOfTheValley: lilyOfTheValley(p)
        case .nightBloom: nightBloom(p)
        }
    }

    private mutating func soil(_ planter: Planter) {
        let rim: UInt32
        switch planter {
        case .terracotta: rim = 0x7B4A39
        case .porcelain: rim = 0x365B82
        case .moon: rim = 0x564765
        case .willow: rim = 0x805738
        case .koi: rim = 0x396A6A
        case .lantern: rim = 0x694B42
        case .aurora: rim = 0x616287
        case .horizon: rim = 0x514E78
        }
        blocks([(78,191,84,3),(72,194,96,12),(69,197,102,6)], rim)
        blocks([(81,194,78,3),(75,197,90,6),(81,203,78,3)], 0x614936)
        blocks([(84,197,9,3),(99,194,6,3),(138,197,9,3),(153,200,6,3)], 0x926345)
    }

    private mutating func body(_ planter: Planter) {
        switch planter {
        case .terracotta: terracottaBody()
        case .porcelain: porcelainBody()
        case .moon: moonBody()
        case .willow: willowBody()
        case .koi: koiBody()
        case .lantern: lanternBody()
        case .aurora: auroraBody()
        case .horizon: horizonBody()
        }
    }

    func draw(in context: GraphicsContext) {
        for mark in marks {
            context.fill(mark.path, with: .color(mark.color), style: FillStyle(antialiased: false))
        }
    }

    func contains(_ point: CGPoint) -> Bool {
        marks.reversed().contains { $0.path.contains(point) }
    }

    var potBounds: CGRect {
        marks.indices.filter { !foliage.contains($0) }.reduce(CGRect.null) {
            $0.union(marks[$1].path.cgPath.boundingBoxOfPath)
        }
    }

    func onPot(_ point: CGPoint) -> Bool {
        marks.indices.reversed().contains { !foliage.contains($0) && marks[$0].path.contains(point) }
    }

    func onGlazedPot(_ point: CGPoint) -> Bool {
        guard Self.planterViewport.contains(point),
              let top = marks.indices.reversed().first(where: { marks[$0].path.contains(point) }) else { return false }
        // The first soil mark is the raised lip. The exposed earth and any
        // foliage over it do not reflect a glaze glint.
        return top >= foliage.upperBound || (top == 0 && foliage.lowerBound > 0)
    }

    mutating func fill(_ path: Path, _ color: UInt32, opacity: Double = 1) {
        marks.append(Mark(path: path, color: opacity == 1 ? ink(color) : ink(color).opacity(opacity)))
    }

    func point(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ t: Double) -> CGPoint {
        let u = 1 - t
        return pt(u*u*a.x + 2*u*t*b.x + t*t*c.x, u*u*a.y + 2*u*t*b.y + t*t*c.y)
    }
}

struct PlantCanvas: View {
    let drawing: BotanicalDrawing
    var viewport = CGRect(origin: .zero, size: BotanicalDrawing.size)
    var glint: PlanterGlintFrame?
    // Rendering, pointer hit tests, and panel placement all use the same aspect-fit mapping.
    static func transform(fitting size: CGSize, viewport: CGRect = CGRect(origin: .zero, size: BotanicalDrawing.size)) -> CGAffineTransform {
        let scale = min(size.width / viewport.width, size.height / viewport.height)
        return CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                 tx: (size.width - viewport.width * scale) / 2 - viewport.minX * scale,
                                 ty: (size.height - viewport.height * scale) / 2 - viewport.minY * scale)
    }

    var body: some View {
        Canvas { context, size in
            var ctx = context
            ctx.concatenate(Self.transform(fitting: size, viewport: viewport))
            drawing.draw(in: ctx)
            if let glint { PlanterGlint.draw(glint.planter, progress: glint.progress, in: ctx) }
        }
        .accessibilityHidden(true)
    }
}
