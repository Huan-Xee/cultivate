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
        func padScale(_ g: Double, _ x: Double, _ y: Double) -> CGSize {
            CGSize(width: x*g, height: y*g)
        }
        let left = ease(p,0.20,0.74), right = ease(p,0.30,0.85)
        let root = pt(120,199), leftBase = pt(120-15*main,199-42*main)
        let rightBase = pt(120+16*main,199-56*main)
        let leftTip = pt(leftBase.x-18*left,leftBase.y-40*left)
        let rightTip = pt(rightBase.x+19*right,rightBase.y-40*right)
        stamp(paddle, at: leftTip, cell: padScale(ease(p,0.58,0.94),2.0,2.1), anchor: pt(0.64,0.96), palette: sage)
        stamp(paddle, at: rightTip, cell: padScale(ease(p,0.57,0.93),2.4,2.5), anchor: pt(0.36,0.96), palette: sage)
        stamp(paddle, at: leftBase, cell: padScale(left,3.0,3.0), anchor: pt(0.79,0.92), palette: sage)
        stamp(paddle, at: rightBase, cell: padScale(right,3.0,3.0), anchor: pt(0.22,0.92), palette: sage)
        stamp(paddle, at: root, cell: padScale(main,3.5,4.4), anchor: pt(0.5,0.98), palette: sage)
        let open = ease(p,0.76,1)
        let top = pt(rightTip.x+5*ease(p,0.57,0.93),rightTip.y-40*ease(p,0.57,0.93))
        stamp(bloom, at: top, cell: padScale(open, 2.4 + 0.95 * motion.pulse, 2.4 + 0.45 * motion.pulse), anchor: pt(0.5,0.9),
              palette: [0xA54C5B,0xBE5A62,0xE17875,0xF9A394,0xF7CC78])
    }
}
