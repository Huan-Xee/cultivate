import SwiftUI

/// The luminous side facing the viewer occupies angles from zero through π.
enum HorizonDisk {
    static let center = CGPoint(x: 120, y: 225)
    static let coreRadius: CGFloat = 10

    static func point(at angle: Double) -> CGPoint {
        let c = cos(angle)
        return pt(center.x + 34 * c, center.y - 8 * c + 3 * sin(angle))
    }

    // Precompute stepped arcs once; hover highlights travel the same trajectory.
    static let rear = trace(.pi, 2 * .pi)
    static let front = trace(0, .pi)
    static let hotEdge = trace(0.42, 2.85)
    static let whiteEdge = trace(1.25, 2.48)

    private static func trace(_ start: Double, _ end: Double) -> Path {
        var path = Path()
        var previous: CGPoint?
        for i in 0...96 {
            let p = point(at: start + (end - start) * Double(i) / 96)
            let pixel = pt((p.x / 2).rounded() * 2, (p.y / 2).rounded() * 2)
            if pixel != previous {
                path.addRect(CGRect(x: pixel.x - 1, y: pixel.y - 1, width: 2, height: 2))
                previous = pixel
            }
        }
        return path
    }
}

// Cobalt facets on the left shoulder, violet reflections on the right and a
// recessed black front face. The plinth sits across a real transparent gap.
private let obsidianVessel = PixelStamp([
    ".....13666666666666633333333333333333444444444444443311.....",
    "..15777777777777777555555555555555555555888888888888885511..",
    "136666444444446666333333333333336666666555599944499999993311",
    ".1255555555555555552222222222222222222222444444444444442211.",
    "...136663333333211111111111111111111111111112222999999931...",
    "...136665665222211111111111111111111111111112222344849931...",
    "...136665555222211111111111111111111111111112222344449931...",
    "....1366655552222111111111111111111111111112222344449931....",
    "....1366655522221111111111111111111111111112222344449931....",
    "....1355455522221111111111111111111111111112222344449931....",
    "....1355455522221111111111111111111111111112222344449931....",
    ".....13554552222111111111111111111111111112222344449931.....",
    ".....13333552222111111111111111111111111112222344443331.....",
    "......133335522221111111111111111111111112222344443331......",
    ".......1333352222111111111111111111111112222344443331.......",
    "........13333522221111111111111111111112222344443331........",
    "..........1333352222111111111111111112222344443331..........",
    "...........13555555522222222222222222222344444431...........",
    ".............1356666655553333333888833344444431.............",
    "...............123333333322222222222244444421...............",
    "..................123355555555553333344421.................."
])

private let photonRing = PixelStamp([
    ".....99444.......",
    "...9555666444....",
    "...55761115544...",
    "..5571111111544..",
    "..5711111111154..",
    ".577111111111554.",
    ".471111111111158.",
    "..4811111111138..",
    "..4811111111138..",
    "...88111111133...",
    "...48111122238...",
    "....488112338....",
    ".....2222222....."
])

extension BotanicalDrawing {
    mutating func horizonBody() {
        stamp(obsidianVessel, at: pt(60, 203), cell: CGSize(width: 2, height: 2),
              anchor: .zero, palette: [0x15152B, 0x282646, 0x353565, 0x534782, 0x42558C,
                                       0x748CCE, 0xCFE9FA, 0xA094CD, 0x66539B])
        blocks([(80,205,12,1),(92,204,8,1),(115,205,9,1),(144,205,7,1)], 0xE2E4FF)

        // Small star sights set into the obsidian, with just two illuminated studs.
        blocks([(87,215,2,2),(95,219,1,1),(103,213,2,2),(140,234,1,1),
                (146,229,2,2),(148,233,1,1),(92,237,2,1)], 0x7296A9)
        blocks([(94,214,2,5),(92,216,6,1),(145,226,2,2)], 0x94F5F6)

        fill(HorizonDisk.rear, 0xC06A50)
        stamp(photonRing, at: pt(103, 210), cell: CGSize(width: 2, height: 2),
              anchor: .zero, palette: [0x080910, 0x382139, 0x754052, 0xC24937, 0xFF923B,
                                       0xFFD065, 0xFFF1B0, 0x586D97, 0x953F51])
        fill(HorizonDisk.front.offsetBy(dx: 0, dy: 3), 0x792740)
        fill(HorizonDisk.front.offsetBy(dx: 0, dy: 2), 0xC34B31)
        fill(HorizonDisk.front, 0xFF913B)
        fill(HorizonDisk.hotEdge, 0xFFCF64)
        fill(HorizonDisk.whiteEdge, 0xFFFACE)

        blocks([(94,248,52,3)], 0x38365F)
        blocks([(96,248,48,1),(101,249,15,1)], 0x526C9A)
        blocks([(108,248,16,1)], 0x67ECF0)
    }
}
