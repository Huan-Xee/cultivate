import SwiftUI

private let paddle = PixelStamp([
    ".....1111.....", "...11344311...", "..1344443331..", ".134454333321.",
    ".134545333321.", "13444533333321", "13444333353321", "13443333545321",
    "13435333353321", "13454533333321", ".134533333321.", ".134333533321.",
    ".133335453221.", "..1333353221..", "..1233333221..", "...12333221...",
    "....123321....", ".....1221....."
])
private let bloom = PixelStamp([
    "...1...1...", "..141.141..", "1.1441441.1", "13144344131",
    ".133434331.", "..1335331..", "...12221...", "....111...."
])
private let sage: [UInt32] = [0x396450,0x54846B,0x7AAA86,0xA3C497,0xDEE0AE]

extension BotanicalDrawing {
    mutating func cactus(_ p: Double) {
        let main = min(1, p/0.69)
        let skin: [UInt32], flower: [UInt32]
        switch variant {
        case .original:
            skin = sage
            flower = [0xA54C5B,0xBE5A62,0xE17875,0xF9A394,0xF7CC78]
        case .second:
            skin = [0x557043,0x839249,0xB2BB59,0xD3D576,0xFFF1B9]
            flower = [0xA3484B,0xD45458,0xF4806C,0xFFBA8B,0xFFE49E]
        case .mutation:
            skin = [0x483D73,0x7976B9,0xAAA6EE,0xD3D3FF,0xF8FFF6]
            flower = [0x2D6573,0x3C9494,0x59CEB4,0xBAF9D3,0xF7FFC1]
        case .fourth:
            skin = [0x2E516F,0x407DA1,0x63ADBF,0x98DADE,0xE0FFFF]
            flower = [0x9C642F,0xDB832D,0xF7AC38,0xFFE274,0xFFFAAB]
        }
        func padScale(_ g: Double, _ x: Double, _ y: Double) -> CGSize {
            CGSize(width: x*g, height: y*g)
        }
        let left = ease(p,0.20,0.74), right = ease(p,0.30,0.85)
        let root = pt(120,199), leftBase = pt(120-15*main,199-42*main)
        let rightBase = pt(120+16*main,199-56*main)
        let leftTip = pt(leftBase.x-18*left,leftBase.y-40*left)
        let rightTip = pt(rightBase.x+19*right,rightBase.y-40*right)
        let crown = ease(p, 0.38, 0.87)
        if variant == .fourth {
            stamp(paddle, at: pt(117, 199 - 64 * main), cell: padScale(crown,3.0,5.3),
                  anchor: pt(0.5,0.98), palette: skin)
        }
        stamp(paddle, at: leftTip, cell: padScale(ease(p,0.58,0.94),2.0,2.1), anchor: pt(0.64,0.96), palette: skin)
        stamp(paddle, at: rightTip, cell: padScale(ease(p,0.57,0.93),2.4,2.5), anchor: pt(0.36,0.96), palette: skin)
        stamp(paddle, at: leftBase, cell: padScale(left,3.0,3.0), anchor: pt(0.79,0.92), palette: skin)
        stamp(paddle, at: rightBase, cell: padScale(right,3.0,3.0), anchor: pt(0.22,0.92), palette: skin)
        stamp(paddle, at: root, cell: padScale(main,3.5,4.4), anchor: pt(0.5,0.98), palette: skin)
        if variant == .mutation {
            let g = ease(p, 0.48, 0.89)
            let ghost = PixelStamp(["...1111...",".11233211.","1223333221","1231331321","1231331321","1222332221","1222222221","1212112121","1.11..11.1"])
            stamp(ghost, at: pt(103 + 7 * motion.sway(), 125 - 81 * g - 10 * motion.pulse),
                  cell: padScale(g,3.6,3.6), anchor: pt(0.5,0.5), palette: [0x514276,0xBDCCFA,0xF5FCFF])
        }
        let open = ease(p,0.76,1)
        if variant == .fourth {
            let star = pt(117, 199 - 64 * main - 90 * crown)
            stamp(bloom, at: star, cell: padScale(open, 3.5 + motion.pulse, 3.4),
                  anchor: pt(0.5,0.9), palette: flower, angle: motion.sway() * 0.2)
            return
        }
        if variant == .second {
            let leftFlower = pt(leftTip.x - 4, leftTip.y - 34 * ease(p, 0.58, 0.94))
            stamp(bloom, at: leftFlower, cell: padScale(open, 2.6 + 0.8 * motion.pulse, 2.3),
                  anchor: pt(0.5,0.9), palette: flower, angle: -0.2 + 0.3 * motion.sway(after: 0.18))
        }
        let top = pt(rightTip.x+5*ease(p,0.57,0.93),rightTip.y-40*ease(p,0.57,0.93))
        stamp(bloom, at: top, cell: padScale(open, 2.4 + 0.95 * motion.pulse, 2.4 + 0.45 * motion.pulse), anchor: pt(0.5,0.9),
              palette: flower)
    }
}
