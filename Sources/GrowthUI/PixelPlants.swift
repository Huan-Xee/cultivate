import SwiftUI

/// The numbered inks in each little drawing are grouped into paths once.
/// Stamps can unfold on both axes while keeping their square, stepped contours.
private struct PixelStamp {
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
    static let blade = Self([
        ".............1", "............31", "...........341", "..........3441", ".........34431",
        "........344331", ".......344331.", "......3443331.", ".....34433321.", "....34433321..",
        "....34433221..", "...34433321...", "...34333221...", "..34333221....", "..3433321.....",
        ".3433321......", ".333321.......", ".33321........", "13321.........", "1321..........",
        "121...........", "11............", "1............."
    ])
    static let centerPetal = Self([
        "......11......", ".....1441.....", "....144441....", "...14444431...", "..1444443331..",
        ".144444333331.", ".144443333331.", "14444333333221", "14443333332221", "14333333332221",
        "13333333322221", ".133333332221.", ".123333322221.", "..1223322221..", "...12222221...",
        "....122221....", ".....1221.....", "......11......"
    ])
    static let outerPetal = Self([
        "11............", "141...........", "1441..........", "14441.........", "1444311.......",
        "14443331......", ".14443331.....", ".144433331....", ".1443333331...", "..1433333331..",
        "..13333333321.", "...13333333221", "...12333333221", "....1233333221", ".....122332221",
        "......1222221.", ".......122221.", ".........121..", "..........1..."
    ])
}

private let foliage: [UInt32] = [0x264838, 0x477548, 0x72A44B, 0xA4C968]
private let blades: [UInt32] = [0x254F4A, 0x437868, 0x69A388, 0xA1C29B]
private let whiteBloom: [UInt32] = [0x708766, 0xD9CCAB, 0xFFFADE, 0xF8C757, 0xDB973B]
private let greenBerry: [UInt32] = [0x547345, 0x8CA45D, 0xBDD284, 0xDFE49C, 0xF1E7AC, 0xF5EBBA, 0x30593E, 0x628C46]
private let redBerry: [UInt32] = [0x80343B, 0xB93942, 0xE95750, 0xFF8B6D, 0xFFCE81, 0xFFB89B, 0x30593E, 0x628C46]

extension BotanicalDrawing {
    private mutating func stamp(_ art: PixelStamp, at base: CGPoint, cell: CGSize,
                                anchor: CGPoint, palette: [UInt32], bottomFraction: Double = 1) {
        guard abs(cell.width) > 0.015, cell.height > 0.015, bottomFraction > 0 else { return }
        let transform = CGAffineTransform(translationX: base.x, y: base.y)
            .scaledBy(x: cell.width, y: cell.height)
            .translatedBy(x: -anchor.x * art.width, y: -anchor.y * art.height)
        let reveal = CGRect(x: 0, y: floor(art.height * (1-bottomFraction)), width: art.width, height: art.height)
        for (layer, color) in zip(art.layers, palette) where !layer.isEmpty {
            let visible = bottomFraction >= 1 ? layer : layer.intersection(Path(reveal))
            if !visible.isEmpty { fill(visible.applying(transform), color) }
        }
    }

    private mutating func blocks(_ bands: [(Int, Int, Int, Int)], _ color: UInt32) {
        var path = Path()
        for (x, y, w, h) in bands { path.addRect(CGRect(x: x, y: y, width: w, height: h)) }
        fill(path, color)
    }

    mutating func pixelSoilAndSeed(_ p: Double) {
        blocks([(78,191,84,3),(72,194,96,12),(69,197,102,6)], 0x7B4A39)
        blocks([(81,194,78,3),(75,197,90,6),(81,203,78,3)], 0x614936)
        blocks([(84,197,9,3),(99,194,6,3),(138,197,9,3),(153,200,6,3)], 0x926345)
        let seed = CGRect(x: 115, y: 192, width: 10, height: 6)
        let shrink = 1 - 0.75 * ease(p, 0.05, 0.42)
        let t = CGAffineTransform(translationX: 120, y: 198).scaledBy(x: shrink, y: shrink).translatedBy(x: -120, y: -198)
        fill(Path(seed).applying(t), 0xAB8549)
        fill(Path(CGRect(x: 118, y: 190, width: 6, height: 4)).applying(t), 0xE4C484)
    }

    mutating func pixelPlanter() {
        blocks([(69,203,102,9),(72,212,96,3),(75,215,90,6),(78,221,84,9),
                (81,230,78,9),(84,239,72,9),(90,248,60,3)], 0x81503F)
        blocks([(78,215,84,6),(81,221,78,9),(84,230,72,9),(87,239,66,6),(90,245,60,3)], 0xCB7957)
        blocks([(78,215,12,6),(81,221,12,9),(84,230,9,9),(87,239,6,6)], 0xE49869)
        blocks([(150,218,12,3),(147,221,12,9),(144,230,12,9),(141,239,12,6),(93,245,54,3)], 0xAF604C)
        blocks([(72,203,96,6),(75,209,90,3)], 0xE59B6C)
        blocks([(75,203,45,3)], 0xF6BC88)
        blocks([(150,206,15,3),(78,215,84,3)], 0xB8684D)
        blocks([(117,233,3,3),(120,230,3,3),(123,227,6,3),(114,227,3,3),(117,230,3,3)], 0xAD654D)
    }

    /// Sample each growing stalk on a two-point grid, including its lit edge.
    private mutating func steppedStem(_ a: CGPoint, _ bend: CGPoint, _ end: CGPoint, _ t: Double) {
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

    mutating func strawberry(_ p: Double) {
        let root = pt(120, 199)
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
        for (i, tip) in [pt(75,152), pt(165,146)].enumerated() {
            let delay = Double(i)*0.08
            let t = ease(p, 0.23+delay, 0.72+delay)
            let bend = pt(i == 0 ? 80 : 161, 102)
            steppedStem(root, bend, tip, t)
            let end = point(root,bend,tip,t)
            let bloom = 2.0*ease(p, 0.31+delay, 0.50+delay)*(1-ease(p, 0.50+delay, 0.65+delay))
            stamp(.bloom, at: end, cell: CGSize(width: bloom, height: bloom), anchor: pt(0.5,0.45), palette: whiteBloom)
            let fruit = (i == 0 ? 3.1 : 2.56) * ease(p, 0.45+delay, 0.91+delay)
            let cell = CGSize(width: fruit, height: fruit)
            stamp(.berry, at: end, cell: cell, anchor: pt(0.5,0.07), palette: greenBerry)
            stamp(.berry, at: end, cell: cell, anchor: pt(0.5,0.07), palette: redBerry,
                  bottomFraction: ease(p, 0.68+delay, 0.92+delay))
        }
        let t = ease(p, 0.4, 0.9), tip = pt(140, 83), bend = pt(139, 133)
        steppedStem(root,bend,tip,t)
        let flower = 2.2 * ease(p, 0.53, 1)
        stamp(.bloom, at: point(root,bend,tip,t), cell: CGSize(width: flower,height: flower),
              anchor: pt(0.5,0.5), palette: whiteBloom)
    }

    mutating func tulip(_ p: Double) {
        let root = pt(120,199), bend = pt(119,133), top = pt(135,79)
        let g = min(1, p/0.84)
        let neck = point(root,bend,top,g)
        steppedStem(root,bend,top,g)
        for (i, sign) in [-1.0, 1.0].enumerated() {
            let delay = Double(i)*0.095
            let h = ease(p, delay, 0.78+delay), spread = ease(p, delay+0.08, 0.95)
            stamp(.blade, at: pt(root.x+sign*2,root.y),
                  cell: CGSize(width: sign*(0.7+3.25*spread)*h, height: (i == 0 ? 3.5 : 4.0)*h),
                  anchor: pt(0.04,1), palette: blades)
        }
        let bud = ease(p, 0.27, 0.91), open = ease(p, 0.56, 1)
        let center: [UInt32] = [0xCB7480, 0xDC7D89, 0xF29BA0, 0xFFD2BF]
        let lit: [UInt32] = [0xAA5163, 0xD97581, 0xF49899, 0xFFC6AD]
        let shade: [UInt32] = [0xA24F64, 0xC9657C, 0xE78490, 0xFFB5A3]
        stamp(.centerPetal, at: neck, cell: CGSize(width: bud*(1.77+1.02*open), height: 3.10*bud),
              anchor: pt(0.5,1), palette: center)
        for (i, sign) in [1.0,-1.0].enumerated() {
            let w = (0.72+2.30*open)*bud
            stamp(.outerPetal, at: pt(neck.x+sign*2*bud,neck.y), cell: CGSize(width: sign*w, height: (2.95-0.32*open-Double(i)*0.16)*bud),
                  anchor: pt(0.83,1), palette: i == 0 ? lit : shade)
        }
    }
}
