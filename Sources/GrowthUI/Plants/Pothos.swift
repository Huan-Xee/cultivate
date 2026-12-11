import SwiftUI

// Asymmetric heart with a cream splash following the diagonal midrib.
private let heart = PixelStamp([
    "...111..11.....", "..134411331....", ".13455433321...",
    "1345545333321..", "1355434333321..", "13433344333321.",
    ".1333443433321.", "..123333433221.", "...12233343221.",
    "....1223333221.", ".....122333221.", "......1223221..",
    ".......122221..", "........12221..", ".........121...", "..........1...."
])
private let jade: [UInt32] = [0x32583F,0x518454,0x7DA560,0xAFC276,0xD3D998]
private let moss: [UInt32] = [0x375D43,0x608A54,0x91AF64,0xBDCA7B,0xE1DEA3]

extension BotanicalDrawing {
    mutating func pothos(_ p: Double) {
        let root = pt(120,199)
        let vines: [(CGPoint, CGPoint, Double, Double, Int)]
        let leaf: [UInt32], splash: [UInt32]
        switch variant {
        case .original:
            vines = [(pt(86,117),pt(50,119),0.16,0.79,4), (pt(145,116),pt(125,42),0.0,0.86,6)]
            leaf = jade
            splash = moss
        case .second:
            vines = [(pt(126,79),pt(82,48),0.0,0.88,6), (pt(220,4),pt(180,145),0.10,0.83,6)]
            leaf = [0x2F5757,0x49877B,0x77B59C,0xD3E3CC,0xFBF8D9]
            splash = [0x405C61,0x799C94,0xA7CDBB,0xF2F7E1,0xFFFFF0]
        case .mutation:
            vines = [(pt(105,116),pt(55,63),0.04,0.85,5), (pt(110,83),pt(140,29),0,0.82,6),
                     (pt(194,117),pt(181,84),0.22,0.68,4)]
            leaf = [0x324D76,0x4183A2,0x60CCC3,0xB3F8EB,0xF8FFFF]
            splash = [0x594F92,0x8678D8,0x9CA6FA,0xC6E5FD,0xFFFFFF]
        case .fourth:
            vines = [(pt(1,76),pt(120,42),0.0,0.89,7), (pt(239,76),pt(120,42),0.04,0.89,7)]
            leaf = [0x73562B,0xAE7534,0xE29C42,0xF8CB63,0xFFF4B5]
            splash = [0x575A30,0x888535,0xBDB14B,0xEAD366,0xFFF2A8]
        }
        for (bend, tip, delay, duration, leaves) in vines {
            let reach = min(1,max(0,(p-delay)/duration))
            steppedStem(root,bend,tip,reach)
            for i in 0..<leaves {
                let node = 0.16 + Double(i)*0.81/Double(leaves-1)
                guard reach >= node else { continue }
                let arrival = delay+duration*node
                let unfold = ease(p,arrival,min(1,arrival+0.21))
                let direction = variant == .fourth && bend.x > root.x ? -1.0 : 1.0
                let side = i.isMultiple(of: 2) ? -direction : direction
                let base = point(root,bend,tip,node)
                let end = pt(base.x+side*15*unfold,base.y-13*unfold)
                steppedStem(base,pt(base.x,end.y),end,unfold)
                let scale = (leaves == 6 ? 2.8 : 2.2)*(1-0.17*node)*unfold
                stamp(heart, at: end, cell: CGSize(width: side*scale,height: scale),
                      anchor: pt(0.40,0.12), palette: i.isMultiple(of: 3) ? splash : leaf,
                      angle: side * 0.32 * motion.sway(after: node * 0.34))
            }
        }
    }
}
