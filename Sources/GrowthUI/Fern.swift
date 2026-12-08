import SwiftUI

private struct Frond {
    let base: CGPoint
    let bend: CGPoint
    let end: CGPoint
    let delay: Double
    let width: Double
    let pairs: Int
    let low: UInt32
    let high: UInt32
}

private let fernFronds = [
    Frond(base: pt(120,199), bend: pt(130,80), end: pt(173,49), delay: 0.15, width: 22, pairs: 15, low: 0x32532F, high: 0x799450),
    Frond(base: pt(120,199), bend: pt(77,89), end: pt(28,109), delay: 0.20, width: 20, pairs: 12, low: 0x40562C, high: 0x92A658),
    Frond(base: pt(119,199), bend: pt(116,80), end: pt(66,35), delay: 0, width: 26, pairs: 16, low: 0x536B31, high: 0xB4C76E),
    Frond(base: pt(122,199), bend: pt(143,88), end: pt(209,100), delay: 0.12, width: 25, pairs: 14, low: 0x345A31, high: 0x9AB463),
    Frond(base: pt(120,200), bend: pt(99,137), end: pt(52,145), delay: 0.35, width: 15, pairs: 10, low: 0x456636, high: 0xA7B85E)
]

extension BotanicalDrawing {
    mutating func fern(_ p: Double) {
        for frond in fernFronds {
            let growth = max(0, (p-frond.delay)/(1-frond.delay))
            guard growth > 0 else { continue }
            let reach = min(1, growth/0.93)
            // Taper the printable silhouette down to the hairline at the tip.
            var axis = Path(), opposite = [CGPoint]()
            for i in 0...24 {
                let u = reach*Double(i)/24
                let pos = point(frond.base,frond.bend,frond.end,u)
                let radius = (0.4+growth)*(1-0.92*u)
                let near = pt(pos.x-radius, pos.y)
                if i == 0 { axis.move(to: near) } else { axis.addLine(to: near) }
                opposite.append(pt(pos.x+radius,pos.y))
            }
            for other in opposite.reversed() { axis.addLine(to: other) }
            axis.closeSubpath()
            gradient(axis,colors:[0x7C6A3B,frond.low,frond.high],from:frond.base,to:frond.end)
            // Nodes are spaced along the rachis. Only the portion that has
            // escaped the curled tip can open its lateral divisions.
            for pair in 0..<frond.pairs {
                let u = 0.16 + 0.80*Double(pair)/Double(frond.pairs-1)
                let tangentX = (1-u)*(frond.bend.x-frond.base.x) + u*(frond.end.x-frond.bend.x)
                let tangentY = (1-u)*(frond.bend.y-frond.base.y) + u*(frond.end.y-frond.bend.y)
                let direction = atan2(tangentY, tangentX)
                for side in [-1.0, 1.0] {
                    let node = u + (side > 0 ? 0.008 : 0)
                    let spread = ease(growth, node*0.93, min(1, node*0.93+0.16))
                    guard spread > 0.002 else { continue }
                    let origin = point(frond.base, frond.bend, frond.end, node)
                    let taper = pow(sin(.pi * (0.12 + 0.86*Double(pair)/Double(frond.pairs-1))), 0.65)
                    let length = frond.width * taper * spread * (1+0.06*sin(Double(pair)*1.9+side))
                    let angle = direction + side*(0.22+spread*(1.06-0.32*u+0.075*sin(Double(pair)*0.73)))
                    fernPinna(at: origin, length: length, angle: angle, side: side, low: frond.low, high: frond.high)
                }
            }
            let tip = point(frond.base,frond.bend,frond.end,reach)
            let dx = (1-reach)*(frond.bend.x-frond.base.x)+reach*(frond.end.x-frond.bend.x)
            let dy = (1-reach)*(frond.bend.y-frond.base.y)+reach*(frond.end.y-frond.bend.y)
            let radius = 6 * min(1,growth*8) * (1-ease(growth,0.65,1))
            fiddlehead(at: tip, angle: atan2(dy,dx), radius: radius, dark: frond.low)
        }
        // A younger, still-coiled crozier remains between the open fronds.
        let young = ease(p, 0.44, 1)
        let a = pt(121,200), b = pt(137,150), c = pt(131,99)
        stem(a,b,c,young,width: 3.2*young,color: 0x62753B)
        let tip = point(a,b,c,young)
        fiddlehead(at: tip, angle: -1.65, radius: 8.5*young, dark: 0x506131)
    }

    private mutating func fernPinna(at base: CGPoint, length: Double, angle: Double, side: Double,
                                    low: UInt32, high: UInt32) {
        let transform = CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angle)
        func local(_ u: Double, _ offset: Double = 0) -> CGPoint {
            pt(length*u, length*0.11*u*u*side + offset).applying(transform)
        }
        var lobes = Path(), veins = Path()
        veins.move(to: base)
        veins.addQuadCurve(to: local(1), control: local(0.52, -0.023*length*side))
        for j in 0..<7 {
            let u = Double(j)/8.0
            let breadth = length * 0.24 * pow(1-u, 0.65)
            for edge in [-1.0, 1.0] {
                let start = u + (edge > 0 ? 0.023 : 0)
                let tip = local(start + 0.22, edge*breadth)
                lobes.move(to: local(start))
                lobes.addQuadCurve(to: tip, control: local(start+0.05, edge*breadth*0.98))
                lobes.addQuadCurve(to: local(start+0.135), control: local(start+0.22, edge*breadth*0.55))
                lobes.closeSubpath()
                veins.move(to: local(start+0.044))
                veins.addLine(to: local(start+0.157, edge*breadth*0.76))
            }
        }
        lobes.move(to: local(0.78))
        lobes.addQuadCurve(to: local(1.03), control: local(0.92,-length*0.075))
        lobes.addQuadCurve(to: local(0.78), control: local(0.90,length*0.065))
        lobes.closeSubpath()
        let box = lobes.boundingRect
        gradient(lobes, colors: [high,low], from: pt(box.minX,box.minY), to: pt(box.maxX,box.maxY))
        line(veins, min(0.30,length*0.021), high)
    }

    private mutating func fiddlehead(at base: CGPoint, angle: Double, radius: Double, dark: UInt32) {
        guard radius > 0.035 else { return }
        let t = CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angle)
        var spiral = Path()
        spiral.move(to: base)
        for i in 1...52 {
            let u = Double(i)/52, a = 2.95 * .pi * u, r = radius * (1-0.96*u)
            spiral.addLine(to: pt(sin(a)*r,radius-cos(a)*r).applying(t))
        }
        line(spiral, radius*0.44,dark)
        line(spiral.applying(CGAffineTransform(translationX: -radius*0.05, y: -radius*0.06)), radius*0.19,0xB8BC78)
    }

    mutating func fernPlanter() {
        var body = Path()
        body.move(to: pt(74,203))
        body.addLine(to: pt(84,244))
        body.addCurve(to: pt(156,244), control1: pt(87,253.3), control2: pt(153,253.3))
        body.addLine(to: pt(166,203))
        body.closeSubpath()
        gradient(body, colors: [0x8C5945,0xC48A66,0xD29C77,0xB57A59,0x80513E],
                 from: pt(74,226), to: pt(166,232))
        // Fine mineral flecks are deterministic and shared across all growth frames.
        var light = Path(), dark = Path()
        for i in 0..<245 {
            let x = 76 + Double((i*179)%379)/379*88
            let y = 212 + Double((i*i*23+i*113)%419)/419*36
            let p = pt(x,y)
            guard body.contains(p) else { continue }
            let r = CGFloat(0.18 + Double(i%5)*0.075)
            let speck = CGRect(x:x,y:y,width:1.8*r,height:r)
            if i.isMultiple(of: 3) { light.addEllipse(in:speck) } else { dark.addEllipse(in:speck) }
        }
        fill(light,0xD7A483)
        fill(dark,0xA87154)
        var rim = Path()
        rim.move(to: pt(70,201))
        rim.addCurve(to: pt(170,201), control1: pt(84,214), control2: pt(158,214))
        rim.addLine(to: pt(168,210))
        rim.addCurve(to: pt(72,210), control1: pt(155,220), control2: pt(84,220))
        rim.closeSubpath()
        gradient(rim, colors:[0xA66E51,0xDBAC86,0xCA946C,0x925F46], from:pt(70,202), to:pt(170,212))
    }
}
