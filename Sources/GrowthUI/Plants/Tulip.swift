import SwiftUI

private extension PixelStamp {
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

private let blades: [UInt32] = [0x254F4A, 0x437868, 0x69A388, 0xA1C29B]

extension BotanicalDrawing {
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
                  anchor: pt(0.83,1), palette: i == 0 ? lit : shade, angle: -sign * 0.34 * motion.pulse)
        }
    }
}
