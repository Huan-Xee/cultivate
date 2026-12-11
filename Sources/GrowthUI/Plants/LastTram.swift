import SwiftUI

private let depot = PixelStamp([
    "..........11......................", ".........1221.....................",
    "........12222111111111111111......", ".......1223222222333333333321.....",
    "......123323222222222222222321....", ".....12333223222222333333333221...",
    "....1233343322222222222222223221..", "...122234443222222333333333332221.",
    "..11111111111111111111111111111111", "....155555551666666666666666661...",
    "....154444451555555555555555551...", "....154114451577775155555557751...",
    "....154114451578875155515557751...", "....154444451577775155515557751...",
    "....155555551511115155515551151...", "....166666661666666666616666661...",
    "....111111111111111111111111111..."
])
private let coach = PixelStamp([
    "..........1111111111.......", "......11113333333333111....",
    "...111444444444444444441...", "..15555555555555555555551..",
    ".167771177711777117771661..", ".167871178711787117871661..",
    ".167771177711777117771661..", ".155555555555555555555661..",
    "12222222222222222222222661.", "19422224444444444422222691.",
    "12222222222222222222222661.", ".111111111111111111111111..",
    "....1331...........1331....", ".....11.............11....."
])

private let cherry = PixelStamp([
    ".......23322........", "......2344432..23...", "...222334433322332..",
    "..2334343333334432..", ".243334433224333322.", ".234433332333434332.",
    "..233223323334433322", ".2333322332332234432", "2334433333233333332.",
    "233334322333432222..", ".2233225.233222.5...", "...2...55.55..55....",
    "........511555......", ".........5115.......", ".........515........",
    ".........515........", ".........515........", "........55155......."
])

private let fir = PixelStamp([
    "......1......", ".....131.....", ".....343.....", "....34443....",
    "...1343441...", "....21112....", "...1244311...", "...3434443...",
    "..344343443..", ".11321223111.", "...2134312...", "..134444312..",
    "..344334443..", ".34434333443.", "1343221223311", "...1111111...",
    ".....55......", ".....55......"
])

extension BotanicalDrawing {
    mutating func lastTram(_ p: Double, windowLight: Double) {
        let carPaint: [UInt32], stationPaint: [UInt32], grass: UInt32
        switch variant {
        case .original:
            grass = 0x8FA577
            carPaint = [0x394B4D,0xB85542,0x6B7A76,0xD47350,0xF3D4A0,0x9B5044,0x9EB9AF,0xDCE3C2,0xFFD083]
            stationPaint = [0x465755,0x426E67,0x72A598,0xE7C891,0xF1DDAC,0xB69A73,0x6B8E87,0xB5CEC0]
        case .second:
            grass = 0xA6B873
            carPaint = [0x5B3C56,0xBD5172,0x988190,0xF998AB,0xFFE5DA,0x994664,0x978E9F,0xF5D8D6,0xFFDDA8]
            stationPaint = [0x604755,0x8C536C,0xD88997,0xFFE0AD,0xFFE6C3,0xB27963,0x75948E,0xD3D4BD]
        case .mutation:
            grass = 0x4D5375
            carPaint = [0x222141,0xAE2886,0x4DD3D8,0xFF478F,0xAAF9FE,0x682885,0x64DEEA,0xEEFCFF,0xFDF188]
            stationPaint = [0x29264D,0x6F4089,0xE457C0,0x60DBED,0xE3F9FF,0x4C5194,0x559BAC,0x7CFFF7]
        case .fourth:
            grass = 0xC4DFE7
            carPaint = [0x294368,0x2E669F,0x79A3BB,0x4996CF,0xE9F9F8,0x375267,0x7297BF,0xCBF7FF,0xFFDA78]
            stationPaint = [0x394F69,0x8FB5C8,0xF4FCFF,0xEDB878,0xD28F67,0xA56853,0x6F95B0,0xDAEAF5]
        }
        let island = ease(p, 0, 0.51)
        let width = 3 + 79 * island, depth = 2 + 12 * island
        let center = pt(120, 195 - 27 * island)
        func at(_ x: Double, _ y: Double) -> CGPoint {
            pt(center.x + x * width, center.y + y * depth)
        }
        pixelPolygon([at(-1,0), at(-0.94,0.74), at(-0.54,1.47), at(0.1,2.05), at(0.77,1.36),
                      at(1,0.27), at(0.92,-0.15), at(0,-0.35)], 0x666B55)
        pixelPolygon([at(-1,0), at(-0.82,-0.77), at(-0.26,-1.35), at(0.54,-1.20), at(0.96,-0.50),
                      at(1,0.25), at(0.63,0.94), at(-0.1,1.48), at(-0.76,0.84)], grass)
        pixelPolygon([at(-0.96,0.18), at(-0.66,0.74), at(-0.10,1.17), at(0.14,1.13),
                      at(-0.08,1.45), at(-0.74,0.84)], 0xC1BF83)

        let laid = 0.14 + 0.86 * ease(p, 0, 0.62)
        func rail(_ a: Double, _ inset: Double) -> CGPoint {
            let radius = 15 + 59 * island
            return pt(center.x + (radius - inset) * cos(a),
                      center.y + (2 + 13 * island - inset * 0.29) * sin(a) - 0.085 * radius * cos(a))
        }
        let start = Double.pi * 0.48
        for i in 0...32 where Double(i) / 32 <= laid {
            let a = start + Double(i) * 2 * .pi / 32
            pixelLine([rail(a, -2), rail(a, 7)], width: 3, 0x736654)
        }
        for inset in [0.0, 5.0] {
            let path = (0...64).map { rail(start + 2 * .pi * laid * Double($0) / 64, inset) }
            pixelLine(path, width: 3, 0x515A5A)
            pixelLine(path.map { pt($0.x, $0.y - 1) }, width: 2, 0xC6C5AC)
        }

        // The far rail passes behind the building. The near rail runs in front of its platform.
        let lap = motion.isMoving ? ease(motion.phase, 0, 1) * 2 * Double.pi : 0
        let arrival = ease(p, 0.74, 1), angle = -1.45 + 3.40 * arrival + lap
        let tramPosition = rail(angle, 2)
        let illumination = max(windowLight, motion.pulse, night ? 0.88 : 0)
        func drawCar(_ picture: inout BotanicalDrawing) {
            let appear = ease(p, 0.73, 0.82)
            let size = 2.05 * appear
            guard size > 0 else { return }
            let roof = pt(tramPosition.x + 4 * size, tramPosition.y - 13 * size)
            picture.pixelLine([roof, pt(roof.x + 4 * size, roof.y - 2 * size),
                               pt(roof.x - size, roof.y - 4 * size)], width: max(1,size), 0x505B60)
            picture.stamp(coach, at: tramPosition, cell: CGSize(width: size, height: size), anchor: pt(0.5,1),
                          palette: carPaint)
            if illumination > 0 {
                for column in [3, 8, 13, 18] {
                    let x = tramPosition.x + (CGFloat(column) - coach.width / 2) * size
                    let glass = CGRect(x: x, y: tramPosition.y - (coach.height - 4) * size, width: 3 * size, height: 3 * size)
                    picture.fill(Path(glass), 0xFFF3B0, opacity: illumination)
                }
            }
        }
        if sin(angle) < 0 { drawCar(&self) }
        let built = ease(p, 0.32, 0.78)
        if variant == .second {
            let scale = 3.55 * ease(p, 0.26, 0.76)
            stamp(cherry, at: pt(73,154), cell: CGSize(width: scale, height: scale * 1.22),
                  anchor: pt(0.5,1), palette: [0x634450,0xBA647A,0xF29AAA,0xFFE0DB,0x805259],
                  angle: 0.04 * motion.sway())
        } else if variant == .fourth {
            let pine: [UInt32] = [0x325C70,0x4C8191,0x94C5D4,0xECFDFF,0x535371]
            for (x, height, delay) in [(63.0, 2.9, 0.27), (89.0, 4.5, 0.31), (175.0, 3.25, 0.4)] {
                let scale = height * ease(p, delay, 0.82)
                stamp(fir, at: pt(x, 154), cell: CGSize(width: scale * 0.83, height: scale),
                      anchor: pt(0.5,1), palette: pine)
            }
        }
        if variant == .mutation {
            for (i, x) in [49,72,105,163,184,148,61,128].enumerated() {
                let g = ease(p, 0.43 + Double(i) * 0.037, 0.96)
                let y = 69 + (i * 43) % 69
                let slide = motion.sway() * (i.isMultiple(of: 2) ? 18 : -15)
                if g > 0 {
                    fill(Path(CGRect(x: Double(x) + slide, y: Double(y), width: g * Double(10+i*2), height: 3)),
                         i.isMultiple(of: 2) ? 0x3DE0F2 : 0xFB559B)
                }
            }
        }
        if built > 0 {
            let floor = pt(center.x + 13 * island, center.y - 5 * island)
            pixelPolygon([pt(floor.x - 47*built,floor.y),pt(floor.x + 30*built,floor.y - 10*built),
                          pt(floor.x + 45*built,floor.y - 5*built),pt(floor.x - 34*built,floor.y + 6*built)], 0xC9AF88)
            var paint = stationPaint
            if night {
                paint[3] = 0xFFF9AD
                paint[6] = 0xFFCA65
                paint[7] = 0xFFF5AA
            }
            stamp(depot, at: floor, cell: CGSize(width: 2.28 * (0.35 + 0.65 * built), height: 2.65 * (0.6 + 0.4 * built)),
                  anchor: pt(0.5,1), palette: paint, bottomFraction: built)
        }
        let stand = ease(p, 0.39, 0.80)
        let foot = pt(84, 170), head = pt(84, 170 - 69 * stand)
        if stand > 0 {
            pixelLine([foot, head, pt(head.x + 9 * stand,head.y)], width: 3, 0x486561)
            let x = head.x + 7 * stand
            if night {
                let lamp = CGRect(x: x - 6, y: head.y, width: 13, height: 12)
                var halo = Path(lamp.insetBy(dx: -5, dy: 0))
                halo.addRect(lamp.insetBy(dx: 0, dy: -5))
                fill(halo, 0xFFB75F, opacity: 0.25 * stand)
                fill(Path(lamp), 0xFFDC76, opacity: 0.45 * stand)
            }
            pixelPolygon([pt(x-4,head.y+2),pt(x+5,head.y+2),pt(x+3,head.y+10*stand),
                          pt(x-2,head.y+10*stand)], 0xFFCE7D)
            pixelLine([pt(x-4,head.y),pt(x+5,head.y)], width: 2, 0x355552)
        }
        let sign = ease(p, 0.55, 0.83)
        if sign > 0 {
            let y = 158 - 25 * sign
            pixelLine([pt(175,158),pt(175,y)], width: 3, 0x53665E)
            pixelPolygon([pt(175-8*sign,y-3), pt(175+8*sign,y-3), pt(175+8*sign,y+3), pt(175-8*sign,y+3)], 0xEEE1B9)
            pixelLine([pt(175-4*sign,y),pt(175+4*sign,y)], width: 2, 0x638B80)
        }
        if sin(angle) >= 0 { drawCar(&self) }
        if variant != .original && motion.isMoving {
            let color: UInt32 = variant == .second ? 0xFFC4D0 : 0xEAFBFF
            for i in 0..<12 {
                let x = 55 + (i * 41) % 126
                let y = 76 + (i * 29) % 72
                let flake = CGRect(x: Double(x) + 9 * motion.sway(after: Double(i) / 36),
                                   y: Double(y) + 28 * motion.phase, width: 4, height: 3)
                fill(Path(flake), color, opacity: motion.pulse)
            }
        }
    }
}
