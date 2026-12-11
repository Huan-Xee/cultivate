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

        let bend = pt(96, 1), tip = pt(184, 59)
        let reach = min(1, p / 0.83)
        steppedStem(root, bend, tip, reach)
        for (i, node) in [0.32, 0.46, 0.59, 0.72, 0.84, 0.96].enumerated() {
            let arrival = node * 0.83
            let growth = ease(p, arrival, min(1, arrival + 0.19))
            guard growth > 0 else { continue }
            let joint = point(root, bend, tip, node)
            let drop = CGFloat(24 - i * 3)
            let offset = CGFloat(19 - i)
            let hook = pt(joint.x + offset, joint.y - 9)
            let swing = motion.sway(after: Double(i) * 0.065)
            let stemEnd = pt(joint.x + offset + 5 * swing, joint.y + drop)
            let end = point(joint, hook, stemEnd, growth)
            steppedStem(joint, hook, stemEnd, growth)
            let open = ease(p, arrival + 0.09, min(1, arrival + 0.33))
            let size = (1.92 - CGFloat(i) * 0.13) * growth
            let cell = CGSize(width: size * (0.46 + 0.54 * open), height: size * (0.77 + 0.23 * open))
            let anchor = pt(0.5, 0)
            stamp(bell, at: end, cell: cell, anchor: anchor, palette: [0x688D72,0x9BB695,0xB5C997,0xCDD8A0,0xE2E5AD], angle: -0.40 * swing)
            stamp(bell, at: end, cell: cell, anchor: anchor, palette: [0x6D9188,0xAAC7B0,0xDEE9CD,0xFFFBE4,0xFFFEF4],
                  bottomFraction: open, angle: -0.40 * swing)
        }
    }
}
