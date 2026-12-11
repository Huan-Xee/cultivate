import SwiftUI

private let corolla = PixelStamp([
    ".................11..............",
    "..........11....1221.............",
    ".........12221.12432....1........",
    ".........12332.244321.1221.......",
    ".........244332244331224221......",
    "....1111.24433344433244432.......",
    "...12222214433344433444332.......",
    "...12433334443344333443332.11....",
    "....244333344334433444333222221..",
    "....124433344422222443334444421..",
    ".....24443332255555223344443321..",
    ".11222244442555885855244443332...",
    "112333334425788788786524333321...",
    "122333333325858858856523333211...",
    ".1244444325788788766765244444221.",
    "..1244444258588586566552444444421",
    "...124444258878876676652333333321",
    "..1233333255885665665652333333221",
    ".123333332587867667667524333221..",
    ".2233444442585665665652444442....",
    "122444444325667667667523344442...",
    ".122444333325565665552333334421..",
    "...1112333442255555224443333322..",
    ".....233344433222223334443333211.",
    "....123344433344334433444212211..",
    "....12344443344433443334421......",
    "....12442233344333444333421......",
    "....11211133344233442233421......",
    ".........123442233442122221......",
    ".........123421123442..1111......",
    "..........2221..22421............",
    "..........111...1222.............",
    ".................111............."
])
private let broadLeaf = PixelStamp([
    "..........1111", ".......1113431", ".....113344431", "...11333443321",
    "..133344333321", ".133443333321.", "1344333333221.", "144333332221..",
    "14333322211...", "133322211.....", "1222111.......", "111..........."
])
private let greenBud = PixelStamp([
    "...11...", "..1331..", ".134331.", "13443321", "13333321", ".123321.", "..1221..", "...11..."
])

extension BotanicalDrawing {
    mutating func sunflower(_ p: Double) {
        let nod = motion.sway()
        let root = pt(120,199), bend = pt(104 + 4 * nod,120)
        let tip: CGPoint, petals: [UInt32], tilt: Double
        switch variant {
        case .original:
            tip = pt(139 + 16 * nod,63 + 7 * abs(nod))
            petals = [0xB46B27,0xE39529,0xF5B936,0xFFD65A,0x764629,0x92562E,0xCA8D42,0xAB6C31]
            tilt = 0
        case .second:
            tip = pt(79 - 13 * nod,72 + 6 * abs(nod))
            petals = [0x943436,0xC34C2A,0xED7739,0xFFB659,0x47272A,0x643330,0xC6673C,0x96402B]
            tilt = -0.38
        case .mutation:
            tip = pt(119 + 11 * nod,76 - 6 * motion.pulse)
            petals = [0x6A2C56,0xB03C52,0xFF704D,0xFFD667,0x221F42,0x3B2855,0x9C4971,0x644077]
            tilt = -0.09
        case .fourth:
            tip = pt(155 + 13 * nod,65 + 9 * abs(nod))
            petals = [0x3B4E84,0x4B7CB3,0x70B7DA,0xAAE8F4,0x574062,0x916172,0xFFDA8B,0xD8905E]
            tilt = 0.18
        }
        let reach = min(1,p/0.79)
        steppedStem(root,bend,tip,reach)
        for (node,side,size) in [(0.14,-1.0,2.4),(0.35,1.0,3.1),(0.58,-1.0,2.7),(0.74,1.0,1.8)] {
            let amount = ease(p,node*0.79,min(1,node*0.79+0.32))
            let joint = point(root,bend,tip,node)
            stamp(broadLeaf, at: joint, cell: CGSize(width: side*amount*size,height: amount*size*0.83),
                  anchor: pt(0.04,0.97), palette: [0x405D3B,0x5F854B,0x88A859,0xB0C56E])
        }
        let head = point(root,bend,tip,reach)
        let bud = ease(p,0.31,0.73), open = ease(p,0.50,1)
        if variant == .fourth {
            let sway = motion.sway(after: 0.20)
            let joint = point(root, bend, tip, 0.29)
            let elbow = pt(102, 113), sun = pt(68 - 12 * sway, 106)
            let branch = ease(p, 0.30, 0.87)
            steppedStem(joint, elbow, sun, branch)
            let sideHead = point(joint, elbow, sun, branch)
            let size = 1.88 * ease(p, 0.60, 1)
            stamp(corolla, at: sideHead, cell: CGSize(width: size, height: size), anchor: pt(0.5,0.54),
                  palette: petals, angle: -0.22 - 0.35 * sway)
        }
        stamp(greenBud, at: head, cell: CGSize(width: 2.6*bud,height: 3.0*bud),
              anchor: pt(0.5,0.88), palette: [0x52693D,0x729048,0xA2B952,0xD3CF70])
        stamp(corolla, at: pt(head.x,head.y-9*bud), cell: CGSize(width: 2.56*open,height: 2.48*sqrt(open)),
              anchor: pt(0.5,0.5), palette: petals, angle: tilt + 0.25 * nod)
    }
}
