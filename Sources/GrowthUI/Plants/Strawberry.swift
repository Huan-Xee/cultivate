import SwiftUI

private extension PixelStamp {
    static let upright = Self([
        ".....1.....", "....131....", "...13431...", "..1234331..", "...234431..",
        ".123434331.", "..23434331.", "12343434331", ".123434331.", ".123343321.",
        "..1234321..", "...12321...", "....131....", ".....1....."
    ])
    static let side = Self([
        ".111.......", ".34311.....", "12343311...", ".23344331..", ".123443311.",
        "..12344331.", "..123343321", "...12233321", ".....122321", ".......1221", ".........11"
    ])
    static let bloom = Self([
        "....111....", "...13331...", ".11.2332.1.", "13312331331", "13334433331",
        ".233454332.", "..1234321..", "..1331331..", "..131.131..", "...1...1..."
    ])
    static let berry = Self([
        "...77..77...", "..78877887..", ".1778888771.", "123377733321", "134643353321",
        "134433333321", "123435335321", ".1333333321.", ".1235335321.", "..12333321..",
        "...1235321..", "....12321...", ".....121....", "......1....."
    ])
}

private let foliage: [UInt32] = [0x264838, 0x477548, 0x72A44B, 0xA4C968]
private let whiteBloom: [UInt32] = [0x708766, 0xD9CCAB, 0xFFFADE, 0xF8C757, 0xDB973B]
private let greenBerry: [UInt32] = [0x547345, 0x8CA45D, 0xBDD284, 0xDFE49C, 0xF1E7AC, 0xF5EBBA, 0x30593E, 0x628C46]
private let redBerry: [UInt32] = [0x80343B, 0xB93942, 0xE95750, 0xFF8B6D, 0xFFCE81, 0xFFB89B, 0x30593E, 0x628C46]

extension BotanicalDrawing {
    mutating func strawberry(_ p: Double) {
        let root = pt(120, 199)
        let ripe: [UInt32], petal: [UInt32], fruitTips: [CGPoint]
        switch variant {
        case .original:
            ripe = redBerry
            petal = whiteBloom
            fruitTips = [pt(75,152), pt(165,146)]
        case .second:
            ripe = [0x985967,0xCA8282,0xFFDAD1,0xFFF1DE,0xCC5460,0xFFFFFF,0x476247,0x94AF6A]
            petal = [0xAF5B68,0xDB7C89,0xFFBCC6,0xFFDF76,0xCB7F46]
            fruitTips = [pt(59,143), pt(179,128)]
        case .mutation:
            ripe = [0x354979,0x5577C2,0x83CEFE,0xCEFFFF,0xB179DE,0xFFFFFF,0x215F5B,0x6FCEAD]
            petal = [0x5377AA,0xB0D1FF,0xFBFFFF,0xF9BE68,0xD16667]
            fruitTips = [pt(62,123), pt(155,149), pt(109,110)]
        case .fourth:
            ripe = [0x462E5C,0x71467C,0x9E5BA2,0xCD8DD8,0xFFDCA3,0xF3C7FF,0x285552,0x5D9C8C]
            petal = [0x585077,0xB998C4,0xF8DEF4,0xFDC679,0xD17467]
            fruitTips = [pt(63,140), pt(173,147), pt(113,127)]
        }
        let leaves = [(pt(112,141), pt(110,100), 0.00, 3.35),
                      (pt(106,156), pt(68,131), 0.10, 2.55),
                      (pt(139,142), pt(164,116), 0.17, 2.65)]
        for (bend, tip, delay, maxCell) in leaves {
            let t = min(1, max(0, (p-delay)/0.65))
            steppedStem(root, bend, tip, t)
            let end = point(root, bend, tip, t)
            let g = maxCell * ease(p, delay+0.04, delay+0.62)
            stamp(.upright, at: end, cell: CGSize(width: g, height: g), anchor: pt(0.5,1), palette: foliage)
            for side in [-1.0, 1.0] {
                stamp(.side, at: end, cell: CGSize(width: g*side, height: g*0.85),
                      anchor: pt(1,1), palette: foliage)
            }
        }
        for (i, tip) in fruitTips.enumerated() {
            let delay = Double(i) * (fruitTips.count == 3 ? 0.04 : 0.08)
            let t = ease(p, 0.23+delay, 0.72+delay)
            let bend = pt(i == 2 ? 105 : (i == 0 ? 80 : 161), 102)
            steppedStem(root, bend, tip, t)
            let end = point(root,bend,tip,t)
            let bloom = 2.0*ease(p, 0.31+delay, 0.50+delay)*(1-ease(p, 0.50+delay, 0.65+delay))
            stamp(.bloom, at: end, cell: CGSize(width: bloom, height: bloom), anchor: pt(0.5,0.45), palette: petal)
            let fruit = (i == 0 ? 3.1 : 2.56) * ease(p, 0.45+delay, 0.91+delay)
            let swing = (i == 0 ? 0.35 : -0.33) * motion.sway(after: delay)
            let cell = CGSize(width: fruit, height: fruit)
            stamp(.berry, at: end, cell: cell, anchor: pt(0.5,0.07), palette: greenBerry, angle: swing)
            stamp(.berry, at: end, cell: cell, anchor: pt(0.5,0.07), palette: ripe,
                  bottomFraction: ease(p, 0.68+delay, 0.92+delay), angle: swing)
        }
        let t = ease(p, 0.4, 0.9), tip = pt(140, 83), bend = pt(139, 133)
        steppedStem(root,bend,tip,t)
        let flower = 2.2 * ease(p, 0.53, 1)
        stamp(.bloom, at: point(root,bend,tip,t), cell: CGSize(width: flower,height: flower),
              anchor: pt(0.5,0.5), palette: petal)
        if variant == .second {
            let upper = pt(83, 83), elbow = pt(119, 129)
            steppedStem(root, elbow, upper, t)
            stamp(.bloom, at: point(root, elbow, upper, t), cell: CGSize(width: flower, height: flower),
                  anchor: pt(0.5,0.5), palette: petal, angle: 0.25 * motion.sway())
        }
    }
}
