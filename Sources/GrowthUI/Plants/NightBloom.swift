import SwiftUI

extension BotanicalDrawing {
    mutating func nightBloom(_ p: Double) {
        let root = pt(119, 198)
        // The flower tube emerges sideways from a flattened cactus segment.
        for (tip, bend, delay, width) in [(pt(75, 141), pt(90, 184), 0.0, 9.0),
                                          (pt(96, 96), pt(122, 155), 0.04, 11.0),
                                          (pt(158, 125), pt(151, 175), 0.14, 9.0)] {
            let g = ease(p, delay, 0.73 + delay)
            let control = pt(root.x + (bend.x - root.x) * g, root.y + (bend.y - root.y) * g)
            blade(from: root, through: control, to: point(root, bend, tip, g), width: width * g,
                  shadow: 0x37675C, light: 0x619880, vein: 0xA0BA86)
        }
        let tube = ease(p, 0.30, 0.72)
        guard tube > 0 else { return }
        let base = point(root, pt(122, 155), pt(96, 96), 0.7 * ease(p, 0.04, 0.77))
        let elbow = pt(136, 134), neck = pt(145, 88)
        let center = point(base, elbow, neck, tube)
        let stalk = (0...14).map { point(base, elbow, neck, tube * Double($0) / 14) }
        pixelLine(stalk, width: 5, 0x925963)
        pixelLine(stalk, width: 2, 0xD49586)

        let bud = ease(p, 0.37, 0.71), open = ease(p, 0.60, 1)
        // The outer sepals peel back first, then the ivory petals spread at different depths.
        for layer in 0..<3 {
            let count = [9, 9, 7][layer]
            let opening = ease(p, 0.52 + Double(layer) * 0.055, 0.95 + Double(layer) * 0.025)
            let halfFan = [2.15, 1.72, 1.20][layer] - (0.25 + Double(layer) * 0.13) * motion.pulse
            let colors: (UInt32, UInt32, UInt32) = [(0x995F73,0xC28089,0xEDAC9D),
                                                      (0x9D9FB2,0xE3DDD8,0xFFF1DB),
                                                      (0xB8B7C4,0xFFF9E9,0xFFFDF3)][layer]
            for i in 0..<count {
                let side = Double(2 * i) / Double(count - 1) - 1
                let angle = -Double.pi / 2 + side * (0.14 + halfFan * opening) + 0.13
                let length = ([51.0, 43.0, 29.0][layer] + (i.isMultiple(of: 2) ? 4 : -2)) * bud
                let tip = pt(center.x + cos(angle) * length, center.y + sin(angle) * length)
                let bend = pt(center.x + (tip.x - center.x) * 0.52 - side * (5 + 7 * opening),
                              center.y + (tip.y - center.y) * 0.45 + opening * 9)
                let width = [2.6, 7.7, 6.8][layer] * bud * (0.4 + 0.6 * opening)
                blade(from: center, through: bend, to: tip, width: width,
                      shadow: colors.0, light: colors.1, vein: colors.2)
            }
        }
        for i in 0..<6 where open > 0 {
            let dx = Double(i * 3 - 3) * open
            let end = pt(center.x + dx, center.y - (12 + Double(i % 3) * 4) * open)
            let knee = pt(center.x + dx * 0.45, center.y - 8 * open)
            pixelLine([center, knee, end], width: 2, 0xD4A260)
            fill(Path(CGRect(x: end.x.rounded(), y: end.y.rounded(), width: 3 * open, height: 3 * open)), 0xFFDC78)
        }
    }
}
