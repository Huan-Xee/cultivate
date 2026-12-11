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
        let vines = [(pt(86,117),pt(50,119),0.16,0.79,4),
                     (pt(145,116),pt(125,42),0.0,0.86,6)]
        for (bend, tip, delay, duration, leaves) in vines {
            let reach = min(1,max(0,(p-delay)/duration))
            steppedStem(root,bend,tip,reach)
            for i in 0..<leaves {
                let node = 0.16 + Double(i)*0.81/Double(leaves-1)
                guard reach >= node else { continue }
                let arrival = delay+duration*node
                let unfold = ease(p,arrival,min(1,arrival+0.21))
                let side = i.isMultiple(of: 2) ? -1.0 : 1.0
                let base = point(root,bend,tip,node)
                let end = pt(base.x+side*15*unfold,base.y-13*unfold)
                steppedStem(base,pt(base.x,end.y),end,unfold)
                let scale = (leaves == 6 ? 2.8 : 2.2)*(1-0.17*node)*unfold
                stamp(heart, at: end, cell: CGSize(width: side*scale,height: scale),
                      anchor: pt(0.40,0.12), palette: i.isMultiple(of: 3) ? moss : jade,
                      angle: side * 0.32 * motion.sway(after: node * 0.34))
            }
        }
    }
}
