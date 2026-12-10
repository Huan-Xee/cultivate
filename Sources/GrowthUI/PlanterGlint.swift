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
        }
    }

    private static func pulse(_ progress: Double, from start: Double, to end: Double) -> Double {
        guard progress > start, progress < end else { return 0 }
        return sin(.pi * (progress - start) / (end - start))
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
