import SwiftUI

extension BotanicalDrawing {
    /// Scan horizontal pixel rows so curved petals and cut rock use the same sharp edges as the stamps.
    mutating func pixelPolygon(_ points: [CGPoint], _ color: UInt32, grid: CGFloat = 2) {
        guard points.count >= 3, let bottom = points.map(\.y).max(), let top = points.map(\.y).min() else { return }
        var path = Path()
        for y in stride(from: floor(top / grid) * grid, to: bottom, by: grid) {
            let scan = y + grid / 2
            var cuts = [CGFloat]()
            var a = points[points.count - 1]
            for b in points {
                if (a.y > scan) != (b.y > scan) {
                    cuts.append(a.x + (scan - a.y) * (b.x - a.x) / (b.y - a.y))
                }
                a = b
            }
            cuts.sort()
            for i in stride(from: 1, to: cuts.count, by: 2) {
                let x = (cuts[i - 1] / grid).rounded() * grid
                let end = (cuts[i] / grid).rounded() * grid
                if end > x { path.addRect(CGRect(x: x, y: y, width: end - x, height: grid)) }
            }
        }
        if !path.isEmpty { fill(path, color) }
    }

    mutating func pixelLine(_ points: [CGPoint], width: CGFloat, _ color: UInt32) {
        guard let first = points.first else { return }
        var path = Path()
        var start = first
        var lastPixel: CGPoint?
        for end in points.dropFirst() {
            let n = max(1, Int(ceil(hypot(end.x - start.x, end.y - start.y) / 1.5)))
            for i in 0...n {
                let t = CGFloat(i) / CGFloat(n)
                let p = pt(((start.x + (end.x - start.x) * t) / 2).rounded() * 2,
                           ((start.y + (end.y - start.y) * t) / 2).rounded() * 2)
                if p != lastPixel {
                    path.addRect(CGRect(x: p.x - floor(width / 2), y: p.y - floor(width / 2), width: width, height: width))
                    lastPixel = p
                }
            }
            start = end
        }
        fill(path, color)
    }

    /// Two faces of a tapered petal or leaf meet at a bent midrib.
    mutating func blade(from base: CGPoint, through bend: CGPoint, to tip: CGPoint, width: CGFloat,
                        shadow: UInt32, light: UInt32, vein: UInt32) {
        guard width > 0.3 else { return }
        var left = [CGPoint](), right = [CGPoint](), midrib = [CGPoint]()
        for i in 0...12 {
            let t = CGFloat(i) / 12
            let p = point(base, bend, tip, t)
            let dx = (1 - t) * (bend.x - base.x) + t * (tip.x - bend.x)
            let dy = (1 - t) * (bend.y - base.y) + t * (tip.y - bend.y)
            let spread = width * pow(max(0, sin(.pi * t)), 0.87) / max(0.01, hypot(dx, dy))
            left.append(pt(p.x + dy * spread, p.y - dx * spread))
            right.append(pt(p.x - dy * spread, p.y + dx * spread))
            midrib.append(p)
        }
        pixelPolygon(left + right.reversed(), shadow)
        pixelPolygon(left + midrib.reversed(), light)
        pixelLine(Array(midrib[2...9]), width: 2, vein)
    }
}
