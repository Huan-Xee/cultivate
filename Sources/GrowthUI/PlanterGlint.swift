import GrowthCore
import SwiftUI

enum PlanterGlint {
    static func draw(_ planter: Planter, progress: Double, in context: GraphicsContext) {
        guard progress > 0, progress < 1 else { return }
        switch planter {
        case .terracotta:
            return
        case .porcelain:
            let glaze = Color(red: 0.48, green: 0.84, blue: 1)
            star(at: pt(89, 205), radius: 5, light: pulse(progress, from: 0, to: 0.53), tint: glaze, in: context)
            star(at: pt(119, 221), radius: 7, light: pulse(progress, from: 0.20, to: 0.83), tint: glaze, in: context)
            star(at: pt(154, 225), radius: 4, light: pulse(progress, from: 0.51, to: 1), tint: glaze, in: context)
        case .moon:
            moonbeam(progress, in: context)
            let gold = Color(red: 1, green: 0.79, blue: 0.41)
            // Catch the light on the existing gilt stars, then along the upper rim.
            star(at: pt(95, 224), radius: 5, light: pulse(progress, from: 0.15, to: 0.56), tint: gold, in: context)
            star(at: pt(140, 228), radius: 8, light: pulse(progress, from: 0.48, to: 0.91), tint: gold, in: context)
            star(at: pt(159, 206), radius: 4, light: pulse(progress, from: 0.64, to: 1), tint: gold, in: context)
        case .willow:
            sunlitWeave(progress, in: context)
        case .koi:
            koiRipple(progress, in: context)
        case .lantern:
            lanternLight(progress, in: context)
        case .aurora:
            crystalLight(progress, in: context)
        case .horizon:
            horizonPass(progress, in: context)
        }
    }

    private static func pulse(_ progress: Double, from start: Double, to end: Double) -> Double {
        guard progress > start, progress < end else { return 0 }
        return sin(.pi * (progress - start) / (end - start))
    }

    private static func sunlitWeave(_ progress: Double, in context: GraphicsContext) {
        let straw = Color(red: 1, green: 0.88, blue: 0.57)
        for (index, reed) in [pt(84, 217), pt(100, 227), pt(117, 226), pt(126, 223), pt(147, 227)].enumerated() {
            let start = Double(index) * 0.13
            let light = pulse(progress, from: start, to: start + 0.48)
            var strand = Path()
            strand.addRect(CGRect(x: reed.x - 3, y: reed.y + 2, width: 5, height: 2))
            strand.addRect(CGRect(x: reed.x, y: reed.y, width: 5, height: 2))
            context.fill(strand, with: .color(straw.opacity(light * 0.83)), style: FillStyle(antialiased: false))
        }
    }

    private static func koiRipple(_ progress: Double, in context: GraphicsContext) {
        let water = Color(red: 0.76, green: 1, blue: 0.89)
        // Two broken, stepped rings catch the glaze in succession.
        for delay in [0.0, 0.28] {
            let t = (progress - delay) / 0.72
            guard t > 0, t < 1 else { continue }
            let radius = (17 + t * 17).rounded(), height = (4 + t * 5).rounded()
            let x = 120.0, y = 225.0
            var ring = Path()
            let inner = (radius * 0.60).rounded()
            for direction in [-1.0, 1.0] {
                let edge = direction < 0 ? x - radius : x + inner
                ring.addRect(CGRect(x: edge, y: y - height + 2, width: radius - inner, height: 2))
                ring.addRect(CGRect(x: edge, y: y + height - 2, width: radius - inner, height: 2))
                ring.addRect(CGRect(x: x + direction * radius, y: y - 1, width: 2, height: 3))
            }
            ring.addRect(CGRect(x: x - inner + 2, y: y + height, width: inner * 2 - 4, height: 2))
            context.fill(ring, with: .color(water.opacity(sin(.pi * t) * 0.80)), style: FillStyle(antialiased: false))
        }
    }

    private static func lanternLight(_ progress: Double, in context: GraphicsContext) {
        let honey = Color(red: 1, green: 0.80, blue: 0.34)
        let flame = Color(red: 1, green: 0.92, blue: 0.64)
        for (index, x) in [84, 120, 155].enumerated() {
            let light = pulse(progress, from: Double(index) * 0.18, to: 0.64 + Double(index) * 0.18)
            let width = index == 1 ? 13 : 4
            var pane = Path()
            pane.addRect(CGRect(x: x - width + 2, y: 218, width: 2 * width - 4, height: 19))
            pane.addRect(CGRect(x: x - width, y: 221, width: 2 * width, height: 12))
            context.fill(pane, with: .color(honey.opacity(light * 0.52)), style: FillStyle(antialiased: false))
            star(at: pt(CGFloat(x), 227), radius: index == 1 ? 7 : 4, light: light, tint: flame, in: context)
        }
    }

    private static func crystalLight(_ progress: Double, in context: GraphicsContext) {
        // Refractions cross the cool facets in order, followed by one flash on the rim.
        let colors = [Color(red: 0.59, green: 0.98, blue: 1),
                      Color(red: 0.82, green: 0.74, blue: 1),
                      Color(red: 0.73, green: 1, blue: 0.87)]
        let facets = [(x: 84, step: 1), (x: 122, step: -1), (x: 147, step: -2)]
        for (index, facet) in facets.enumerated() {
            let light = pulse(progress, from: Double(index) * 0.16, to: 0.59 + Double(index) * 0.16)
            var flash = Path()
            for row in 0..<9 {
                let width = 3 + 2 * min(row, 8 - row)
                let x = facet.x + row * facet.step
                flash.addRect(CGRect(x: x - width / 2, y: 215 + row * 2, width: width, height: 2))
            }
            context.fill(flash, with: .color(colors[index].opacity(light * 0.61)), style: FillStyle(antialiased: false))
        }
        star(at: pt(142, 216), radius: 7, light: pulse(progress, from: 0.46, to: 0.87), tint: colors[1], in: context)
        star(at: pt(150, 208), radius: 4, light: pulse(progress, from: 0.70, to: 1), tint: colors[2], in: context)
    }

    private static func horizonPass(_ progress: Double, in context: GraphicsContext) {
        let center = HorizonDisk.center
        let angle = .pi * (0.96 + 2 * ease(progress, 0.02, 0.92))
        let strength = pulse(progress, from: 0, to: 0.96)
        let copper = Color(red: 1, green: 0.39, blue: 0.14)
        let gold = Color(red: 1, green: 0.83, blue: 0.39)
        let ice = Color(red: 0.66, green: 0.97, blue: 1)
        let pixelated = FillStyle(antialiased: false)

        // Sample the same tilted orbit as the engraving. Only its near side
        // may cross the black silhouette. Build each tail band as a single path.
        var wake = Path(), fire = Path(), head = Path()
        for step in 0...36 {
            let theta = angle - Double(step) * 0.042
            let p = HorizonDisk.point(at: theta)
            if sin(theta) < 0, hypot(p.x - center.x, p.y - center.y) < HorizonDisk.coreRadius + 3 { continue }
            let x = p.x.rounded(), y = p.y.rounded()
            wake.addRect(CGRect(x: x - 2, y: y - 1, width: 4, height: 3))
            if step <= 20 { fire.addRect(CGRect(x: x - 1, y: y, width: 3, height: 2)) }
            if step <= 6 { head.addRect(CGRect(x: x, y: y, width: 2, height: 2)) }
        }
        context.fill(wake, with: .color(copper.opacity(0.78 * strength)), style: pixelated)
        context.fill(fire, with: .color(gold.opacity(strength)), style: pixelated)
        context.fill(head, with: .color(.white.opacity(strength)), style: pixelated)
        let near = max(0, sin(angle))
        star(at: HorizonDisk.point(at: angle), radius: 5, light: near * strength, tint: gold, in: context)

        // A cool image of the disk crests over the core during the occultation.
        let crest = .pi * (1 + ease(progress, 0.09, 0.54))
        var lens = Path()
        for step in 0...16 {
            let t = max(.pi, crest - Double(step) * 0.057)
            let x = (center.x + 13 * cos(t)).rounded(), y = (center.y + 12 * sin(t)).rounded()
            lens.addRect(CGRect(x: x, y: y - 1, width: 2, height: 2))
        }
        context.fill(lens, with: .color(ice.opacity(pulse(progress, from: 0.05, to: 0.61))), style: pixelated)

        // Light runs outward along the detached foot, leaving its air gap clear.
        let baseLight = pulse(progress, from: 0.62, to: 1)
        let distance = (14 * ease(progress, 0.62, 0.94)).rounded()
        var foot = Path()
        for x in [center.x - distance, center.x + distance] {
            foot.addRect(CGRect(x: x - 2, y: 248, width: 4, height: 2))
        }
        context.fill(foot, with: .color(ice.opacity(baseLight)), style: pixelated)
    }

    private static func star(at p: CGPoint, radius: CGFloat, light: Double, tint: Color, in context: GraphicsContext) {
        guard light > 0 else { return }
        let ray = max(1, (radius * light).rounded())
        let style = FillStyle(antialiased: false)
        var rays = Path()
        rays.addRect(CGRect(x: p.x - ray, y: p.y - 1, width: ray * 2, height: 2))
        rays.addRect(CGRect(x: p.x - 1, y: p.y - ray - 1, width: 2, height: ray * 2 + 2))
        rays.addRect(CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4))
        context.fill(rays, with: .color(tint.opacity(light)), style: style)

        let core = max(1, (ray * 0.6).rounded())
        var spark = Path()
        spark.addRect(CGRect(x: p.x - core, y: p.y - 1, width: 2 * core, height: 2))
        spark.addRect(CGRect(x: p.x - 1, y: p.y - core, width: 2, height: 2 * core))
        context.fill(spark, with: .color(.white.opacity(light)), style: style)
    }

    // Only the gilded lip and the glazed face reflect the passing light.
    private static let moonGlaze: Path = {
        var path = Path()
        path.addRect(CGRect(x: 69, y: 203, width: 102, height: 9))
        path.addRect(CGRect(x: 75, y: 212, width: 90, height: 24))
        path.addRect(CGRect(x: 78, y: 236, width: 84, height: 3))
        path.addRect(CGRect(x: 81, y: 239, width: 78, height: 3))
        return path
    }()

    private static func moonbeam(_ progress: Double, in context: GraphicsContext) {
        let t = ease(progress, 0, 0.90)
        guard t > 0, t < 1 else { return }
        let center = 40 + 158 * t
        var wash = Path(), silver = Path(), trailing = Path()
        // Quantize the diagonal edge in two-point steps to match the stepped pottery.
        for y in stride(from: 203, to: 242, by: 2) {
            let x = (center + Double(222 - y) * 0.52).rounded()
            wash.addRect(CGRect(x: x - 9, y: Double(y), width: 18, height: 2))
            silver.addRect(CGRect(x: x + 2, y: Double(y), width: 4, height: 2))
            trailing.addRect(CGRect(x: x - 14, y: Double(y), width: 2, height: 2))
        }
        let style = FillStyle(antialiased: false)
        var reflection = context
        reflection.clip(to: moonGlaze, style: style)
        let amber = Color(red: 1, green: 0.84, blue: 0.62)
        let pearl = Color(red: 1, green: 0.97, blue: 0.84)
        reflection.fill(wash, with: .color(amber.opacity(0.25)), style: style)
        reflection.fill(silver, with: .color(pearl.opacity(0.44)), style: style)
        reflection.fill(trailing, with: .color(pearl.opacity(0.23)), style: style)
    }
}
