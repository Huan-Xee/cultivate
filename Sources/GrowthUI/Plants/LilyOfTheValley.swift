import SwiftUI

private let bell = PixelStamp([
    ".....11.....", "...123331...", "..12344431..", ".1234444431.",
    ".1245444431.", ".1345444431.", "..13444431..", "..13444431..",
    ".1344444431.", "123433433421", "1321.11.1231", ".11......11."
])

extension BotanicalDrawing {
    mutating func lilyOfTheValley(_ p: Double) {
        let root = pt(116, 198)
        for (tip, bend, delay, width) in [(pt(50, 97), pt(81, 174), 0.0, 15.0),
                                          (pt(114, 69), pt(86, 145), 0.07, 13.0),
                                          (pt(169, 119), pt(154, 163), 0.14, 11.0)] {
            let reach = ease(p, delay, 0.93 + delay / 2)
            blade(from: root, through: point(root, root, bend, sqrt(reach)),
                  to: point(root, bend, tip, reach), width: width * reach,
                  shadow: 0x41735A, light: 0x76A476, vein: 0xB1C98B)
        }

        switch variant {
        case .original:
            bellStem(p, bend: pt(96, 1), tip: pt(184, 59), tint: [0x6D9188,0xAAC7B0,0xDEE9CD,0xFFFBE4,0xFFFEF4])
        case .second:
            bellStem(p, bend: pt(134, -14), tip: pt(53, 69), tint: [0x985878,0xCA809B,0xEFA8B0,0xFFD3D5,0xFFF2DF])
        case .mutation:
            let amber: [UInt32] = [0x8E4636,0xC57139,0xF7A137,0xFFE179,0xFFFAC7]
            bellStem(p, bend: pt(68,9), tip: pt(158,62), tint: amber)
            bellStem(ease(p,0.14,1), bend: pt(152,60), tip: pt(188,119), tint: amber)
        case .fourth:
            let tint: [UInt32] = [0x4C7197,0x79AFCA,0xA2DFEC,0xDAFAFF,0xFFFEFF]
            bellStem(max(0, (p - 0.12) / 0.88), bend: pt(105, 31), tip: pt(45, 85), tint: tint)
            bellStem(p, bend: pt(116, -4), tip: pt(183, 53), tint: tint)
        }
    }

    private mutating func bellStem(_ p: Double, bend: CGPoint, tip: CGPoint, tint: [UInt32]) {
        let root = pt(116, 198)
        let direction = tip.x < root.x ? -1.0 : 1.0
        let reach = min(1, p / 0.83)
        steppedStem(root, bend, tip, reach)
        for (i, node) in [0.32, 0.46, 0.59, 0.72, 0.84, 0.96].enumerated() {
            let arrival = node * 0.83
            let growth = ease(p, arrival, min(1, arrival + 0.19))
            guard growth > 0 else { continue }
            let joint = point(root, bend, tip, node)
            let drop = CGFloat(24 - i * 3)
            let offset = CGFloat(19 - i) * direction
            let hook = pt(joint.x + offset, joint.y - 9)
            let swing = direction * motion.sway(after: Double(i) * 0.065)
            let stemEnd = pt(joint.x + offset + 5 * swing, joint.y + drop)
            let end = point(joint, hook, stemEnd, growth)
            steppedStem(joint, hook, stemEnd, growth)
            let open = ease(p, arrival + 0.09, min(1, arrival + 0.33))
            let size = (1.92 - CGFloat(i) * 0.13) * growth
            let cell = CGSize(width: size * (0.46 + 0.54 * open), height: size * (0.77 + 0.23 * open))
            let anchor = pt(0.5, 0)
            stamp(bell, at: end, cell: cell, anchor: anchor, palette: [0x688D72,0x9BB695,0xB5C997,0xCDD8A0,0xE2E5AD], angle: -0.40 * swing)
            stamp(bell, at: end, cell: cell, anchor: anchor, palette: tint,
                  bottomFraction: open, angle: -0.40 * swing)
        }
    }
}
