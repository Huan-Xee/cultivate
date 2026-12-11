import SwiftUI

private let curl = PixelStamp([
    "..1111.", ".133331", "1331131", "131.131", "1311131", "133331.", ".1311..", ".131...", "..11..."
])

extension BotanicalDrawing {
    mutating func fern(_ p: Double) {
        let base = pt(120,198)
        let fronds: [(CGPoint,CGPoint,Double,Double,UInt32,UInt32)]
        let curlPalette: [UInt32]
        switch variant {
        case .original:
            fronds = [
                (pt(127,91),pt(170,48),0.14,20,0x44663D,0x789457),
                (pt(84,104),pt(33,105),0.18,18,0x4E733F,0x8DA953),
                (pt(112,92),pt(76,31),0.0,25,0x73873B,0xB2C75D),
                (pt(151,102),pt(201,91),0.09,22,0x597B40,0x97B34E),
                (pt(98,136),pt(54,146),0.32,17,0x658943,0xB0C45A)
            ]
            curlPalette = [0x4C663C,0x749050,0xA4B85B]
        case .second:
            fronds = [
                (pt(104,75),pt(134,40),0.0,26,0x7A342F,0xC3633C),
                (pt(71,82),pt(43,76),0.12,22,0xA04E30,0xDC793D),
                (pt(149,79),pt(197,55),0.18,22,0x954330,0xDE8357),
                (pt(113,102),pt(89,57),0.23,18,0xA05A35,0xEDA04B),
                (pt(88,139),pt(40,151),0.31,21,0xB96635,0xE4A15F)
            ]
            curlPalette = [0x8B473C,0xC2784A,0xFFD778]
        case .mutation:
            fronds = [(pt(133,117),pt(193,57),0.06,22,0x246785,0x46B4B5),
                      (pt(74,106),pt(51,63),0.08,21,0x3A5381,0x62C6C4),
                      (pt(107,125),pt(145,24),0,26,0x53408D,0x808EDB),
                      (pt(66,143),pt(32,125),0.29,19,0x26796F,0xA5D571),
                      (pt(180,143),pt(196,138),0.22,21,0x366A8A,0x6EDCB0),
                      (pt(79,105),pt(100,37),0.12,22,0x265D98,0x5BDCBD)]
            curlPalette = [0x4C3585,0xF2A347,0xFFF09B]
        case .fourth:
            fronds = [
                (pt(119,94),pt(120,23),0.0,23,0x385779,0x85B6DA),
                (pt(96,94),pt(66,44),0.08,20,0x456A8F,0x83CBE4),
                (pt(144,94),pt(174,44),0.08,20,0x456A8F,0x83CBE4),
                (pt(64,113),pt(27,99),0.17,19,0x548BA6,0xA7E4EB),
                (pt(176,113),pt(213,99),0.17,19,0x548BA6,0xA7E4EB),
                (pt(86,156),pt(49,153),0.29,16,0x4C7F9A,0xC2F8F8),
                (pt(154,156),pt(191,153),0.29,16,0x4C7F9A,0xC2F8F8)
            ]
            curlPalette = [0x3B698C,0x68A5B4,0xBBF1F1]
        }
        for (bend,tip,delay,width,dark,lit) in fronds {
            let g = max(0,(p-delay)/(1-delay))
            let reach = min(1,g/0.93)
            guard reach > 0 else { continue }
            steppedStem(base,bend,tip,reach)
            var shade = Path(), light = Path()
            for i in 0..<12 {
                let u = 0.18+Double(i)*0.069
                let unfold = ease(g,u*0.93,min(1,u*0.93+0.20))
                guard unfold > 0 else { continue }
                let a = point(base,bend,tip,u)
                let b = point(base,bend,tip,u+0.02)
                let along = atan2(b.y-a.y,b.x-a.x)
                let length = width*unfold*(0.35+0.65*sin((u-0.07)*Double.pi))
                let steps = max(1,Int(ceil(length/1.8)))
                for side in [-1.0,1.0] {
                    let angle = along + side * (0.40 + 0.65 * unfold + 0.55 * motion.sway(after: u * 0.38))
                    for step in 0...steps {
                        let t = Double(step)/Double(steps)
                        let x = ((a.x+length*t*cos(angle))/2).rounded()*2
                        let y = ((a.y+length*t*sin(angle)-3*t*t)/2).rounded()*2
                        let size = step < steps && t < 0.72 ? 4.0 : 2.0
                        shade.addRect(CGRect(x:x-2,y:y,width:size+2,height:size))
                        light.addRect(CGRect(x:x-2,y:y,width:size,height:2))
                    }
                }
            }
            fill(shade,dark)
            fill(light,lit)
            let coil = 1.4*min(1,g*6)*(1-ease(g,0.63,1))
            stamp(curl, at: point(base,bend,tip,reach), cell: CGSize(width:coil,height:coil),
                  anchor: pt(0.30,1), palette: [dark, dark, lit])
        }
        let young = ease(p,0.44,1), bend = pt(143,151), top = pt(136,112)
        steppedStem(base,bend,top,young)
        stamp(curl, at: point(base,bend,top,young),cell: CGSize(width:2*young,height:2*young),
              anchor: pt(0.3,1), palette: curlPalette)
    }
}
