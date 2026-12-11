import GrowthCore
import SwiftUI

private let satelliteSprite = EventSprite([
    ".........1.........", ".........13........", "........1431.......",
    "111111.144331111111", "1223211144441123321", "1332315146661522231",
    "1223211146661133321", "111111.13331.111111", "........151........",
    ".......15551.......", "........7.7........"
], [0x354262, 0x4B7CBB, 0x8DB9E4, 0xE0F6FB, 0xE0A351, 0x7F91B3, 0xFFE89C])

private let sakura = EventSprite([
    "......1.1......", ".....12321.....", ".....13331.....", ".111.12321.111.",
    "123321232123321", ".1333324233331.", "123332454233321", ".1112345432111.",
    "....1234321....", "...133212331...", "..13331.13331..", "...1321.1231...",
    "...1.1...1.1..."
], [0xA85570, 0xF59DA8, 0xFFD5D9, 0xFFF8E2, 0xF7B83E])

private let comet = EventSprite([
    "...1...........2..", "...1.........232..", "..131......2332...", "1113111..23332....",
    "..131..2333332....", "...1.23333322.....", "....23555532......", "...23544452....1..",
    "..235444452...131.", "..235444452..11311", "..23544452....131.", "...235552......1..",
    "....2222.........."
], [0xD5FAFF,0x655CAB,0xA48CDD,0xFFFFD5,0xF3C568])

private let windChime = EventSprite([
    ".....1.....", ".....1.....", "....121....", "...13331...", "..1433331..",
    ".144333331.", ".144333331.", "14333333331", "12222222221", "....151....",
    ".....1.....", "....161....", "....161....", "....161....", "....151....", ".....1....."
], [0x405374,0x7093B3,0x89E1E3,0xDFFFF4,0xE9B456,0xE891A8])

private let honeyPot = EventSprite([
    "...1111111...", "..122224441..", "...1111111...", "..133344531..", ".13444555531.",
    "1335535333531", "1345335333531", "1345333333331", "1343311111331", "1333166666131",
    "1333166666131", "1333311111331", ".13333333331.", "..111111111.."
], [0x75502E, 0xCA7D38, 0xE89C39, 0xFFF3BA, 0xFFCD45, 0xFFE18B])

private let fireLamp = EventSprite([
    "....111....", "...1...1...", "..1111111..", "..1333331..", ".122444221.",
    ".124454421.", ".124555421.", ".124555421.", ".124454421.", ".122444221.",
    "..1333331..", "..1111111..", ".....1.....", "....161...."
], [0x614139,0xD1773D,0xA05C32,0xFFD65E,0xFFFBD1,0xDD6340])

private extension GardenSecret {
    var icon: EventSprite {
        switch self {
        case .satellite: return satelliteSprite
        case .petals: return sakura
        case .constellation: return comet
        case .chimes: return windChime
        case .honey: return honeyPot
        case .lanterns: return fireLamp
        }
    }
}

extension BotanicalDrawing {
    mutating func secretPortrait(_ secret: GardenSecret, at center: CGPoint, scale: Double) {
        sprite(secret.icon, at: center, scale: scale, angle: secret == .satellite ? -0.32 : 0)
    }

    mutating func drawSecret(_ secret: GardenSecret, phase: Double) {
        let turn = 2 * Double.pi * phase
        switch secret {
        case .satellite:
            // The orbital path sits above the exposed fossil rather than crossing its skull.
            func orbit(_ a: Double) -> CGPoint {
                pt(120 + 88 * cos(a), 54 + 24 * sin(a) - 12 * cos(a))
            }
            for i in 0..<40 {
                let spot = orbit(2 * .pi * Double(i) / 40)
                fill(Path(CGRect(x: spot.x, y: spot.y, width: 2, height: 2)), 0x94CBEB, opacity: 0.75)
            }
            let angle = turn * 1.35 + 0.7
            for i in 1...6 {
                spark(at: orbit(angle - Double(i) * 0.085), radius: 3.4 - Double(i) * 0.4,
                      ink: 0xC6F7FF, brightness: 1 - Double(i) / 7)
            }
            sprite(secret.icon, at: orbit(angle), scale: 1.75 + 0.32 * sin(angle), angle: -0.31 * cos(angle))
        case .petals:
            for i in 0..<23 {
                let delay = Double(i) * 0.024
                let t = (phase - delay) / 0.46
                guard t > 0, t < 1 else { continue }
                let x = 40 + Double(i * 43 % 140) + 19 * sin(t * 5 + Double(i))
                let y = 35 + 150 * t
                let size = (i.isMultiple(of: 4) ? 0.95 : 0.48) * sqrt(sin(.pi * t))
                sprite(sakura, at: pt(x, y), scale: size, angle: t * 5 + Double(i))
            }
        case .constellation:
            let stars = [pt(39,122),pt(49,76),pt(82,52),pt(114,24),pt(166,21),pt(205,55),pt(215,101)]
            let sweep = ease(phase, 0, 0.78) * Double(stars.count - 1)
            for i in stars.indices where Double(i) <= sweep {
                if i + 1 < stars.count {
                    let t = min(1, sweep - Double(i))
                    let a = stars[i], b = stars[i + 1]
                    let tip = pt(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)
                    pixelLine([a, tip], width: 1, 0x9783D3)
                    if t < 1 { sprite(comet, at: tip, scale: 1.1, angle: 0.4) }
                }
                spark(at: stars[i], radius: 6 + 2 * sin(turn * 3 + Double(i)), ink: 0xC5F6FF)
            }
        case .chimes:
            for (index, x) in [48.0, 117, 192].enumerated() {
                let beat = turn * 2 + Double(index) * 0.86
                let anchor = pt(x, index == 1 ? 18 : 38)
                let drop = index == 1 ? 14.0 : 24.0
                let center = pt(x + 9 * sin(beat), anchor.y + drop)
                pixelLine([anchor, center], width: 1, 0xD1DFFF)
                sprite(windChime, at: center, scale: 1.44, angle: -0.22 * sin(beat))
                spark(at: pt(center.x + 10, center.y + 15), radius: 4 + 3 * cos(beat), ink: 0x72EBE0)
            }
        case .honey:
            let jar = pt(54, 177)
            sprite(honeyPot, at: jar, scale: 2.1)
            let t = ease(phase, 0, 1)
            let carrier = point(pt(177, 47), pt(43, 24), pt(56, 145), t)
            visitorPortrait(.bee, at: carrier, scale: 1.55, facing: -1, wing: abs(cos(turn * 15)), bob: 0)
            for i in 0..<6 {
                let fall = (phase - 0.05 - Double(i) * 0.13) / 0.24
                guard fall > 0, fall < 1 else { continue }
                let drop = point(carrier, pt(55, carrier.y - 3), pt(54, 164), fall)
                let size = 6 * sin(.pi * fall)
                fill(Path(CGRect(x: drop.x, y: drop.y, width: size, height: size * 1.4)), 0xFFC33F)
            }
        case .lanterns:
            for i in 0..<5 {
                let t = (phase - Double(i) * 0.092) / 0.63
                guard t > 0, t < 1 else { continue }
                let x = 38 + 40 * Double(i) + 9 * sin(7 * t + Double(i))
                let center = pt(x, 180 - 151 * t)
                let size = sqrt(sin(.pi * t))
                let glow = CGRect(x: x - 13 * size, y: center.y - 13 * size, width: 26 * size, height: 26 * size)
                fill(Path(glow), 0xFFD885, opacity: 0.22)
                sprite(fireLamp, at: center, scale: 1.6 * size, angle: sin(t * 7) * 0.1)
                spark(at: pt(x + 13, center.y + 6), radius: 4 * size, ink: 0xFFE979)
            }
        }
    }
}
