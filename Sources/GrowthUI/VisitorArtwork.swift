import GrowthCore
import SwiftUI

private let butterflyWing = EventSprite([
    "......1111", "....112441", "...1235431", "..12333321", ".123332121",
    "123322221.", "12211111..", "11225521..", ".12333321.", ".12343421.",
    "..112321..", "....111..."
], [0x353554, 0x4668A3, 0x5AC3D1, 0xD5F8EF, 0xFFDA83])

private let butterflyBody = EventSprite([
    "1...1", ".1.1.", "..1..", ".121.", ".121.", "..2..", "..2..", "..1.."
], [0x392F4C, 0x746286])

private let beeBody = EventSprite([
    "....111111...", "..1123123311.", ".13223123331.", "1112231231131",
    ".132231233311", "..1123122211.", "....111111...", "....1..1....."
], [0x53342A, 0xE4912F, 0xFFDA58])

private let beeWing = EventSprite([
    ".111...", "13221..", "132221.", ".12221.", "..1111.", "....11."
], [0x567D90, 0xB2E1EE, 0xF7FFFF])

private let ladybug = EventSprite([
    "....11111....", "..11334331...", ".1323332311..", ".13332333311.",
    "1323333323111", "1333233331141", "1223323221111", ".11111111111.",
    "..1..1..1..1."
], [0x342C38, 0x8C3538, 0xEB5143, 0xFFF2C2])

private let robin = EventSprite([
    ".........11111....", "........1233321...", ".......133333321..", ".......132311321..",
    "......123331133155", ".....122366444115.", "....12226664441...", "1..122366664441...",
    "111223266664441...", ".1122226644441....", "..11226644441.....", "....11111111......",
    "......1...1.......", "......11..11......"
], [0x2C4051, 0x3D6C86, 0x689EAB, 0xFFF1CE, 0xDB8B38, 0xE78B50])

private let robinWing = EventSprite([
    "11111.....", ".1233111..", ".12333321.", "..12233221", "...1112211", "......111."
], [0x2C4051, 0x437B99, 0x8DBCC5])

private let tabby = EventSprite([
    "........1......1.", "........11....11.", "........16111161.", "........12424221.",
    ".......1224242221", ".......1232323231", ".......1222123121", "....1111222333331",
    "...12542223333311", "..12242222233331.", "..1422242223331..", ".12222422222331..",
    ".12422222222331..", ".12222222223331..", ".12222222223221..", "..1333311331331..",
    "...111111111111.."
], [0x673A2C, 0xEF963A, 0xFFF0CD, 0xB95427, 0xFFCA69, 0xF0A591])

extension BotanicalDrawing {
    mutating func drawVisitor(_ visitor: GardenVisitor, phase: Double, growth: Double) {
        let arrive = ease(phase, 0, 0.29), leave = ease(phase, 0.70, 1)
        let flying = 1 - arrive + leave
        let wave = phase * 2 * Double.pi
        let bob = sin(wave * 3)
        let height = 90 * pow(growth, 0.6)
        let flutter = 0.5 + 0.5 * cos(24 * wave)
        let center: CGPoint
        let scale: Double
        var facing = 1.0
        switch visitor {
        case .butterfly:
            let x = 26 + 65 * arrive + 121 * leave + 6 * sin(wave * 2)
            let y = 168 - height - 42 * flying + (6 + 12 * flying) * bob
            center = pt(x, max(28, y))
            scale = 1.65
        case .bee:
            let x = 26 + 126 * arrive + 60 * leave + 8 * bob
            let y = 153 - height * 0.65 - 44 * flying + 4 * sin(wave * 5)
            center = pt(x, y)
            scale = 1.65
        case .ladybug:
            // Touch down on the raised lip, then take a few small steps.
            let steps = ease(phase, 0.34, 0.63)
            center = pt(22 + 64 * arrive + 42 * steps + 90 * leave, 193 - 75 * flying + bob)
            scale = 1.45
        case .bird:
            let hop = sin(.pi * ease(phase, 0.40, 0.53))
            center = pt(26 + 119 * arrive + 15 * hop + 68 * leave, 185 - 112 * flying - 11 * hop + bob)
            scale = 2
        case .cat:
            facing = phase < 0.74 ? 1 : -1
            let step = 3 * abs(sin(wave * 8)) * flying
            center = pt(33 + 20 * (arrive - leave), 225 - step)
            scale = 2.35
        }
        let wing = visitor == .bird ? flutter * flying : flutter
        visitorPortrait(visitor, at: center, scale: scale, facing: facing, wing: wing, bob: bob)
    }

    mutating func visitorPortrait(_ visitor: GardenVisitor, at center: CGPoint, scale: Double,
                                  facing: Double, wing: Double, bob: Double) {
        func offset(_ x: Double, _ y: Double) -> CGPoint {
            pt(center.x + x * scale * facing, center.y + y * scale)
        }
        switch visitor {
        case .butterfly:
            for side in [-1.0, 1.0] {
                stamp(butterflyWing.pixels, at: center,
                      cell: CGSize(width: side * scale * (0.32 + 0.68 * wing), height: scale),
                      anchor: pt(0, 0.55), palette: butterflyWing.colors, angle: side * 0.14 * bob)
            }
            sprite(butterflyBody, at: center, scale: scale)
        case .bee:
            for side in [-1.0, 1.0] {
                stamp(beeWing.pixels, at: offset(0, -2),
                      cell: CGSize(width: scale * side * 0.86, height: scale * (0.48 + 0.52 * wing)),
                      anchor: pt(0.82, 0.92), palette: beeWing.colors)
            }
            sprite(beeBody, at: center, scale: scale, facing: facing)
        case .ladybug:
            sprite(ladybug, at: center, scale: scale, angle: bob * 0.09)
        case .bird:
            sprite(robin, at: center, scale: scale)
            stamp(robinWing.pixels, at: offset(0.5, 0.5), cell: CGSize(width: scale, height: scale),
                  anchor: pt(0.9, 0.3), palette: robinWing.colors, angle: 1.05 * wing - 0.32)
        case .cat:
            let tail = [offset(-4, 6), offset(-9, 5), offset(-10, 1), offset(-10 + 1.2 * bob, -1)]
            pixelLine(tail, width: 3.5 * scale, 0x673A2C)
            pixelLine(tail, width: 2.0 * scale, 0xF2A341)
            sprite(tabby, at: center, scale: scale, facing: facing)
            if bob < -0.8 {
                for x in [3.0, 6.0] {
                    let eye = offset(x, -2.0)
                    fill(Path(CGRect(x: eye.x - scale, y: eye.y - scale,
                                     width: 2 * scale, height: 2 * scale)), 0xEF963A)
                    pixelLine([offset(x - 0.75, -2), offset(x + 0.75, -2)], width: 1, 0x673A2C)
                }
            }
        }
    }
}
