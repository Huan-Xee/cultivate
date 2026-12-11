import SwiftUI

/// The numbered inks in each little drawing are grouped into paths once.
/// Stamps can unfold on both axes while keeping their square, stepped contours.
struct PixelStamp {
    let layers: [Path]
    let width: CGFloat
    let height: CGFloat

    init(_ rows: [String]) {
        width = CGFloat(rows.map(\.count).max() ?? 0)
        height = CGFloat(rows.count)
        var paths = [Path](repeating: Path(), count: 9)
        for (y, row) in rows.enumerated() {
            for (x, ink) in row.enumerated() {
                guard let i = ink.wholeNumberValue, i > 0 else { continue }
                paths[i-1].addRect(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        layers = paths
    }
}

extension BotanicalDrawing {
    mutating func stamp(_ art: PixelStamp, at base: CGPoint, cell: CGSize,
                                anchor: CGPoint, palette: [UInt32], bottomFraction: Double = 1, angle: Double = 0) {
        guard abs(cell.width) > 0.015, cell.height > 0.015, bottomFraction > 0 else { return }
        let transform = CGAffineTransform(translationX: base.x, y: base.y)
            .rotated(by: angle)
            .scaledBy(x: cell.width, y: cell.height)
            .translatedBy(x: -anchor.x * art.width, y: -anchor.y * art.height)
        let reveal = CGRect(x: 0, y: floor(art.height * (1-bottomFraction)), width: art.width, height: art.height)
        for (layer, color) in zip(art.layers, palette) where !layer.isEmpty {
            let visible = bottomFraction >= 1 ? layer : layer.intersection(Path(reveal))
            if !visible.isEmpty { fill(visible.applying(transform), color) }
        }
    }

    mutating func blocks(_ bands: [(Int, Int, Int, Int)], _ color: UInt32) {
        var path = Path()
        for (x, y, w, h) in bands { path.addRect(CGRect(x: x, y: y, width: w, height: h)) }
        fill(path, color)
    }

    mutating func seed(_ p: Double) {
        let seed = CGRect(x: 115, y: 192, width: 10, height: 6)
        let shrink = 1 - 0.75 * ease(p, 0.05, 0.42)
        let t = CGAffineTransform(translationX: 120, y: 198).scaledBy(x: shrink, y: shrink).translatedBy(x: -120, y: -198)
        fill(Path(seed).applying(t), 0xAB8549)
        fill(Path(CGRect(x: 118, y: 190, width: 6, height: 4)).applying(t), 0xE4C484)
    }

    /// Sample each growing stalk on a two-point grid, including its lit edge.
    mutating func steppedStem(_ a: CGPoint, _ bend: CGPoint, _ end: CGPoint, _ t: Double) {
        guard t > 0 else { return }
        var shadow = Path(), light = Path()
        let steps = max(1, Int(ceil(80*t)))
        for index in 0...steps {
            let p = point(a, bend, end, Double(index)*t/Double(steps))
            let x = (p.x/2).rounded()*2, y = (p.y/2).rounded()*2
            shadow.addRect(CGRect(x: x-2, y: y-2, width: 4, height: 4))
            light.addRect(CGRect(x: x-2, y: y-2, width: 2, height: 2))
        }
        fill(shadow, 0x497649)
        fill(light, 0x97B46A)
    }

}
