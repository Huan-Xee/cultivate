import SwiftUI

private let leaflet = PixelStamp([
    ".....11111", "...1134431", "..13344331", ".134433321", "1344333321",
    "133333321.", "133333221.", "12332211..", "122211....", "111......."
])
private let tendril = PixelStamp([
    "....1111.", "...133331", "..1311131", "..131.131", "..1313311",
    "..131111.", "..131....", ".131.....", ".131.....", "131......", "11......."
])
private let pod = PixelStamp([
    "....111..", "...13431.", "...12221.", "..1233321", "..1234321", ".12344321",
    ".12333321", "123433321", "123443321", "12333321.", "12343321.", ".123321..",
    ".123321..", "..1221...", "..121....", "...1....."
])
private let splitPod = PixelStamp([
    "......111...", ".....13431..", "....123321..", "...12555221.",
    "...15665521.", "..125655521.", "..125555221.", ".1225552221.",
    ".1256655211.", "1256665521..", "1255555521..", "1225552221..",
    ".125555221..", ".15665521...", ".12565521...", "..1255221...",
    "..123321....", "...1221.....", "...121......", "....1......."
])
private let blossom = PixelStamp([
    "...11111....", ".113444311..", "13344444331.", "134444443331",
    "134334433321", ".12333333221", "..122553221.", "....122211..", ".....11....."
])

extension BotanicalDrawing {
    mutating func pea(_ p: Double) {
        let base = pt(120,199), bend = pt(86,123)
        let tip: CGPoint, split: [UInt32], closed: [UInt32], petals: [UInt32]
        switch variant {
        case .original:
            tip = pt(144,53)
            split = [0x42683F,0x679550,0x98BE62,0xDFE893,0xB5D473,0xE0EF9F]
            closed = [0x537742,0x88A955,0xB1CA68,0xCFDD80]
            petals = [0x697454,0xC4B999,0xE9DDBF,0xFFFADE,0xEBBF68]
        case .second:
            tip = pt(123,47)
            split = [0x422B57,0x775087,0xA4689D,0xE5A4BE,0xE0C17E,0xFEE7AF]
            closed = [0x502D67,0x744982,0xAA689D,0xF3ACCA]
            petals = [0x8D456B,0xB85F92,0xEFA9CE,0xFFF1EB,0xF6BB66]
        case .mutation:
            tip = pt(104,42)
            split = [0x283658,0x4D52AE,0x8E77ED,0x5DE4DE,0xFD8CDA,0xFFFADF]
            closed = [0x253563,0x484899,0x8372DF,0xF0B4FF]
            petals = [0x375688,0x52AFE6,0x6CDFEE,0xCEFFF4,0xFFE190]
        case .fourth:
            tip = pt(157,46)
            split = [0x965A22,0xBA752C,0xE9A33D,0xFFE489,0xF6C44F,0xFFF2A7]
            closed = [0x98612D,0xD68835,0xF6BC50,0xFFEC90]
            petals = [0x97753A,0xDB9B44,0xFFDD81,0xFFF9C3,0xEB8255]
        }
        let reach = min(1,p/0.84)
        steppedStem(base,bend,tip,reach)
        let leaves: [UInt32] = [0x385C43,0x609253,0x89B565,0xBCD580]
        for (node,side,size) in [(0.13,-1.0,2.8),(0.31,1.0,3.6),(0.50,-1.0,2.8),(0.72,1.0,2.6)] {
            let g = ease(p,node*0.84,min(1,node*0.84+0.26))
            stamp(leaflet, at: point(base,bend,tip,node), cell: CGSize(width:size*g*side,height:size*g*0.82),
                  anchor: pt(0.05,0.96), palette: leaves)
        }
        let coil = 2.15*ease(p,0.35,0.94)
        stamp(tendril, at: point(base,bend,tip,reach),cell: CGSize(width: coil * (1 + 0.32 * motion.pulse), height: coil),
              anchor: pt(0.08,1),palette: leaves, angle: 0.48 * motion.sway())
        let nodes = variant == .fourth ? [0.42, 0.60, 0.78] : [0.44, 0.65]
        for (index,node) in nodes.enumerated() {
            let side = index.isMultiple(of: 2) ? -1.0 : 1.0
            let joint = point(base,bend,tip,node)
            let arch = pt(joint.x+side*34,joint.y-29), end = pt(joint.x+side*44,joint.y-4)
            let branch = ease(p,node*0.84,node*0.84+0.24)
            steppedStem(joint,arch,end,branch)
            let g = ease(p,0.47+0.11*Double(index),0.96)
            let swell = ease(p,0.59+0.1*Double(index),1)
            let angle = variant == .original ? 0 : side * 0.36 * motion.sway(after: Double(index) * 0.10)
            stamp(index == 0 ? splitPod : pod, at: point(joint,arch,end,branch),
                  cell: CGSize(width: -side*(1.6+1.3*swell)*g,height:(index == 0 ? 2.55 : 3.1)*g),
                  anchor: pt(0.65,0.02),palette: index == 0 ? split : closed, angle: angle)
        }
        let g = ease(p,0.54,0.96), joint = point(base,bend,tip,0.80)
        let flower = pt(joint.x-18*g,joint.y-9*g)
        steppedStem(joint,pt(joint.x-10*g,flower.y),flower,g)
        stamp(blossom, at: flower,cell: CGSize(width:2.4*g,height:2.4*g),
              anchor: pt(0.58,0.95),palette: petals)
    }
}
