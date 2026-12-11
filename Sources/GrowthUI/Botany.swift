import SwiftUI
import GrowthCore

func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

private func ink(_ hex: UInt32) -> Color {
    Color(.sRGB, red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
          blue: Double(hex & 255) / 255, opacity: 1)
}

private func moonlight(_ hex: UInt32) -> Color {
    switch hex {
    case 0xFFF3B0, 0xFFCE7D, 0xFFDC76, 0xFFB75F, 0xFFF9AD, 0xFFCA65, 0xFFF5AA, 0xFFFEEA:
        return ink(hex)
    default: break
    }
    let red = Double(hex >> 16) / 255
    let green = Double((hex >> 8) & 255) / 255
    let blue = Double(hex & 255) / 255
    // Keep ivory petal edges luminous as shadows turn indigo.
    let highlight = max(0, min(red, green, blue) - 0.70)
    return Color(.sRGB, red: 0.69 * red + 0.04 + 0.46 * highlight,
                 green: 0.80 * green + 0.03 + 0.45 * highlight,
                 blue: min(1, 0.92 * blue + 0.14), opacity: 1)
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
        let color: UInt32
        let opacity: Double
    }
    private var marks = [Mark]()
    private var foliage = 0..<0
    private(set) var motion = SpecimenMotion()
    private(set) var variant = PlantVariant.original
    private(set) var night = false
    private var fireflies = [CGPoint]()

    init(_ species: Species, progress: Double, planter: Planter = .terracotta, tramLight: Double = 0,
         motion: SpecimenMotion = SpecimenMotion(), variant: PlantVariant = .original, night: Bool = false) {
        self.variant = variant
        self.night = night
        if progress >= 1 { self.motion = motion }
        soil(planter)
        let start = marks.count
        grow(species, progress: progress, tramLight: tramLight)
        foliage = start..<marks.count
        body(planter)
    }

    init(plantOnly species: Species, progress: Double, variant: PlantVariant = .original, night: Bool = false) {
        self.variant = variant
        self.night = night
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
    mutating func overlay(_ layer: BotanicalDrawing, transform: CGAffineTransform, through opening: Path? = nil,
                          palette: [UInt32: UInt32] = [:]) {
        for mark in layer.marks {
            let path = opening.map { mark.path.intersection($0) } ?? mark.path
            if !path.isEmpty {
                fill(path.applying(transform), palette[mark.color] ?? mark.color, opacity: mark.opacity)
            }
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
        if variant == .mutation {
            let colors: [UInt32] = species == .nightBloom || species == .moonDig ? [0xFFE5B2,0xFF8574] : [0xFFFFC8,0x72DFD9]
            for (i, point) in [pt(52,81),pt(182,46),pt(195,116),pt(84,27)].enumerated() {
                let g = ease(p, 0.48 + 0.08 * Double(i), 0.98)
                guard g > 0 else { continue }
                let r = (i.isMultiple(of: 2) ? 4.0 : 6.0) * g * (1 + motion.pulse * 0.6)
                let x = point.x + 4 * motion.sway(), y = point.y - 6 * motion.pulse
                var star = Path(CGRect(x: x-r, y: y-1.5, width: 2*r, height: 3))
                star.addRect(CGRect(x: x-1.5, y: y-r, width: 3, height: 2*r))
                fill(star, colors[i%2], opacity: g)
            }
        }
        if night, !species.isDiorama {
            let rise = ease(p, 0.16, 0.95)
            // The insects are lights only and never extend the mouse hit area.
            for (i, location) in [pt(42, 112), pt(192, 137), pt(71, 54), pt(176, 32)].enumerated()
            where rise > Double(i) * 0.19 {
                let flutter = motion.sway(after: Double(i) * 0.1)
                fireflies.append(pt(120 + (location.x - 120) * rise + 10 * flutter,
                                     183 + (location.y - 183) * rise - 12 * motion.pulse))
            }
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
        let crisp = FillStyle(antialiased: false)
        for (index, mark) in marks.enumerated() {
            let color = night && foliage.contains(index) ? moonlight(mark.color) : ink(mark.color)
            context.fill(mark.path, with: .color(mark.opacity == 1 ? color : color.opacity(mark.opacity)), style: crisp)
        }
        for light in fireflies {
            let center = CGRect(x: light.x.rounded() - 1, y: light.y.rounded() - 1, width: 3, height: 3)
            var glow = Path(center.insetBy(dx: -4, dy: -2))
            glow.addRect(center.insetBy(dx: -2, dy: -4))
            context.fill(glow, with: .color(ink(0xC5EE86).opacity(0.22)), style: crisp)
            context.fill(Path(center.insetBy(dx: -1, dy: -1)), with: .color(ink(0xD9F481).opacity(0.7)), style: crisp)
            context.fill(Path(center), with: .color(ink(0xFFFAC6)), style: crisp)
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
        marks.append(Mark(path: path, color: color, opacity: opacity))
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
