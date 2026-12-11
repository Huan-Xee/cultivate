import GrowthCore
import SwiftUI

private let droplet = EventSprite([
    "...1...", "..131..", "..131..", ".12321.", "1343321",
    "1343321", "1233321", ".12221.", "..111.."
], [0x5291C8, 0x7BC7EF, 0xA5EBF9, 0xEDFFFF])

private let crescent = EventSprite([
    ".....11111...", "...123311....", "..12331......", ".12331.......",
    ".12331.......", "123331.......", "123331.......", "1233331.....1",
    ".123333111131", ".12233333331.", "..122333331..", "...1122211...",
    ".....111....."
], [0xA47746, 0xEBB359, 0xFFF1A3])

private let fish = EventSprite([
    "1.............", "12....11111...", "122.11344421..", ".121333332321.",
    "..13332333121.", ".121244422211.", "122.1122311...", "12....11......",
    "1............."
], [0x9E4133, 0xEA6A3C, 0xFFAB57, 0xFFF0D3])

extension BotanicalDrawing {
    mutating func drawGrowthEffect(_ planter: Planter, phase: Double) {
        let turn = 2 * Double.pi * phase
        switch planter {
        case .terracotta: break
        case .porcelain:
            for i in 0..<7 {
                let t = (phase - Double(i) * 0.075) / 0.55
                guard t > 0, t < 1 else { continue }
                let side = i.isMultiple(of: 2) ? 1.0 : -1.0
                let x = 120 + side * (27 + 32 * t) + 5 * sin(7 * t)
                let y = 204 - (48 + Double(i % 3) * 10) * t
                sprite(droplet, at: pt(x, y), scale: 1.35 * sqrt(sin(.pi * t)))
                spark(at: pt(x - 8, y + 8), radius: 3 * sin(.pi * t), ink: 0xA5F4FF)
            }
        case .moon:
            let rise = ease(phase, 0, 0.8)
            let center = pt(158 + 20 * rise, 211 - 72 * rise)
            sprite(crescent, at: center, scale: 2.1 * sin(.pi * phase), angle: -0.2 - rise * 0.4)
            for i in 0..<8 {
                let angle = Double(i) * 0.53 + 0.8 + 0.42 * phase
                let pos = pt(120 + 62 * cos(angle), 188 - 20 * rise + 25 * sin(angle))
                spark(at: pos, radius: 4 + 3 * cos(turn * 2 + Double(i)), ink: 0xFFE89C)
            }
        case .willow:
            for side in [-1.0, 1.0] {
                let root = pt(120 + side * 37, 214)
                let sway = 5 * sin(turn * 1.6)
                let tip = pt(120 + side * (58 + sway), 149)
                let bend = pt(120 + side * 65, 185)
                let amount = ease(phase, 0, 0.54)
                let stalk = (0...12).map { point(root, bend, tip, amount * Double($0) / 12) }
                pixelLine(stalk, width: 2, 0xDCAE50)
                for i in 0..<9 {
                    let node = 0.32 + 0.07 * Double(i)
                    let bloom = ease(amount, node, node + 0.11)
                    guard bloom > 0 else { continue }
                    let joint = point(root, bend, tip, node)
                    let dx = (i.isMultiple(of: 2) ? 8.0 : -8.0) * bloom
                    blade(from: joint, through: pt(joint.x + dx, joint.y - 5 * bloom),
                          to: pt(joint.x + dx, joint.y - 13 * bloom), width: 3 * bloom,
                          shadow: 0xBB803D, light: 0xEDB84F, vein: 0xFFE28D)
                }
            }
        case .koi:
            for angle in [turn, turn + .pi] {
                let x = 120 + 69 * cos(angle)
                let y = 194 + 18 * sin(angle) - 22 * pow(sin(angle), 2)
                let direction = sin(angle) > 0 ? -1.0 : 1.0
                sprite(fish, at: pt(x, y), scale: 1.65, facing: direction, angle: 0.32 * sin(2 * angle))
                for i in 1...3 {
                    let bubble = pt(x - (12 + 6 * Double(i)) * direction, y - 3 * Double(i))
                    spark(at: bubble, radius: 4 - Double(i) * 0.7, ink: 0xB4FFEC)
                }
            }
        case .lantern:
            for i in 0..<17 {
                let t = (phase - Double(i) * 0.031) / 0.50
                guard t > 0, t < 1 else { continue }
                let x = 120 + Double(i * 29 % 83 - 41) + 6 * sin(9 * t + Double(i))
                let y = 224 - (73 + Double(i % 4) * 11) * t
                let r = 3.5 * sin(.pi * t)
                fill(Path(CGRect(x: x - r, y: y - r, width: 2 * r, height: 3 * r)), 0xFFA532, opacity: 0.48)
                spark(at: pt(x, y), radius: 1.3 * r, ink: 0xFFDA73)
            }
        case .aurora:
            let hues: [UInt32] = [0x8EEDC6, 0x7DCDF7, 0xD798F0]
            for (row, color) in hues.enumerated() {
                var ripple = Path()
                for i in 0..<68 {
                    let u = Double(i) / 67
                    let wave = turn + u * 6 + Double(row) * 0.57
                    let x = CGFloat(52 + 2 * i)
                    let y = (196 + 9 * cos(wave)).rounded()
                    let height = (17 + 24 * pow(sin(wave), 2)) * sin(.pi * u)
                    ripple.addRect(CGRect(x: x, y: y - height, width: 2, height: height))
                }
                fill(ripple, color, opacity: 0.36)
                spark(at: pt(73 + Double(row) * 43, 171 + 14 * sin(turn + Double(row))),
                      radius: 6, ink: color)
            }
        case .horizon:
            for arm in 0..<3 {
                for i in 0..<18 {
                    let t = max(0, phase - Double(i) * 0.008)
                    let angle = Double(arm) * 2 * .pi / 3 + 11 * t * t
                    let radius = 11 + 71 * (1 - t)
                    let spot = pt(120 + radius * cos(angle), 220 + radius * (0.24 * sin(angle) - 0.13 * cos(angle)))
                    let tint: UInt32 = arm == 0 ? 0xFFF2A8 : (arm == 1 ? 0xC39CFF : 0x93EFFF)
                    spark(at: spot, radius: i == 0 ? 6 : 2, ink: tint, brightness: 1 - Double(i) / 18)
                }
            }
        }
    }
}
