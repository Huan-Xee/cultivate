import SwiftUI

private let peaInk: UInt32 = 0x335442

extension BotanicalDrawing {
    private mutating func cel(_ shape: Path, _ color: UInt32, weight: Double = 2.5, ink: UInt32 = peaInk) {
        fill(shape, color)
        line(shape, weight, ink)
    }

    mutating func pea(_ p: Double) {
        let root = pt(120,199), bend = pt(81,130), top = pt(136,56)
        let reach = min(1,p/0.80)
        guard reach > 0 else { return }
        stem(root,bend,top,reach,width: 2+3.2*p,color: peaInk)
        stem(root,bend,top,reach,width: 0.9+1.8*p,color: 0x9FC268)

        for (node,angle,length) in [(0.16,-1.30,36.0),(0.34,1.22,42.0),(0.57,-1.10,36.0),(0.79,-0.59,24.0)] {
            let g = ease(p,node*0.80,min(1,node*0.80+0.29))
            guard g > 0 else { continue }
            let joint = point(root,bend,top,node)
            peaLeaf(at: joint, angle: angle*g, size: length*g)
        }

        let tip = point(root,bend,top,reach)
        tendril(at: tip, size: 13*ease(p,0.19,0.94), angle: -0.55)
        let lower = point(root,bend,top,0.18)
        tendril(at: lower, size: 8*ease(p,0.26,0.69), angle: 0.78)

        for (i, node) in [0.46,0.69].enumerated() {
            let g = ease(p,node*0.80,node*0.80+0.29)
            guard g > 0 else { continue }
            let joint = point(root,bend,top,node)
            let direction = i == 0 ? -1.0 : 1.0
            let hook = pt(joint.x + direction*(i == 0 ? 37 : 43), joint.y-5)
            let elbow = pt(hook.x-direction*5, joint.y-35)
            stem(joint,elbow,hook,g,width: 3.0*g,color: peaInk)
            let head = point(joint,elbow,hook,g)
            let swelling = ease(p,0.45+Double(i)*0.10,0.90+Double(i)*0.10)
            peaPod(at: head, size: (i == 0 ? 45.0 : 39.0)*g, fullness: swelling, mirror: direction, open: i == 0)
        }
        let flower = ease(p,0.55,0.96)
        if flower > 0 {
            let joint = point(root,bend,top,0.8)
            let end = pt(joint.x-19*flower, joint.y-10*flower)
            stem(joint,pt(joint.x-12*flower,end.y),end,flower,width: 2.5*flower,color: peaInk)
            peaBlossom(at: end, scale: flower)
        }
    }

    private mutating func peaLeaf(at base: CGPoint, angle: Double, size: Double) {
        let t = CGAffineTransform(translationX: base.x,y: base.y).rotated(by: angle).scaledBy(x: size,y: size)
        var leaf = Path()
        leaf.move(to: .zero)
        leaf.addCurve(to: pt(-0.06,-1), control1: pt(-0.65,-0.06), control2: pt(-0.46,-0.67))
        leaf.addCurve(to: .zero, control1: pt(0.50,-0.95), control2: pt(0.54,-0.13))
        leaf.closeSubpath()
        cel(leaf.applying(t),0x9BC767,weight: min(2.7,size*0.08))
        var fold = Path()
        fold.move(to: pt(0,-0.05))
        fold.addQuadCurve(to: pt(-0.04,-0.85), control: pt(0.19,-0.55))
        fold.addQuadCurve(to: pt(0,-0.05), control: pt(0.57,-0.38))
        fill(fold.applying(t),0x72A95E)
        var vein = Path()
        vein.move(to: .zero)
        vein.addQuadCurve(to: pt(-0.04,-0.82),control: pt(0.13,-0.48))
        line(vein.applying(t),min(1.6,size*0.05),peaInk)
    }

    private mutating func tendril(at base: CGPoint, size: Double, angle: Double) {
        guard size > 0.04 else { return }
        let t = CGAffineTransform(translationX:base.x,y:base.y).rotated(by:angle).scaledBy(x:size,y:size)
        var curl = Path()
        curl.move(to: .zero)
        curl.addCurve(to: pt(1.1,-1.54),control1: pt(0.6,-0.1),control2: pt(-0.08,-1.55))
        curl.addCurve(to: pt(1.61,-0.35),control1: pt(2.18,-1.62),control2: pt(2.0,-0.28))
        curl.addCurve(to: pt(1.05,-1.01),control1: pt(0.93,-0.12),control2: pt(0.77,-0.84))
        curl.addQuadCurve(to: pt(1.45,-0.83),control: pt(1.4,-1.22))
        line(curl.applying(t),min(3.2,size*0.28),peaInk)
    }

    private mutating func peaPod(at head: CGPoint, size: Double, fullness: Double, mirror: Double, open: Bool) {
        guard size > 0.05 else { return }
        let t = CGAffineTransform(translationX: head.x,y: head.y)
            .rotated(by: -0.17*mirror*fullness).scaledBy(x: size*mirror,y: size)
        let width = 0.11 + 0.19*fullness
        // The growing seeds round out the belly and pull the beak downward.
        var hull = Path()
        hull.move(to: .zero)
        hull.addCurve(to: pt(0.32,0.81), control1: pt(width+0.09,0.08), control2: pt(width+0.47,0.60))
        hull.addQuadCurve(to: pt(0.22,1.09), control: pt(0.22,0.97))
        hull.addCurve(to: pt(-0.03,0.50), control1: pt(0.02,0.98), control2: pt(0.10-width,0.74))
        hull.addQuadCurve(to: .zero, control: pt(0.10-width,0.2))
        hull.closeSubpath()
        cel(hull.applying(t),open ? 0x638F49 : 0xA8CA5C,weight: min(3,size*0.11))
        for (j, spot) in [pt(0.085,0.26),pt(0.16,0.49),pt(0.22,0.70)].enumerated() {
            let r = (0.055 + 0.072*fullness) * (1-Double(j)*0.045)
            let circle = Path(ellipseIn:CGRect(x:spot.x-r,y:spot.y-r,width:r*2,height:r*2)).applying(t)
            fill(circle,open ? 0xC6DF73 : 0xB8D86B)
            line(circle, min(open ? 1.2 : 0.7,size*0.031),open ? 0x577A43 : 0x98B65B)
            let shine = CGRect(x:spot.x-r*0.42,y:spot.y-r*0.61,width:r*0.65,height:r*0.43)
            fill(Path(ellipseIn:shine).applying(t),open ? 0xEDF0A0 : 0xD6E587)
        }
        var seam = Path()
        seam.move(to: pt(-0.015,0.10))
        seam.addQuadCurve(to: pt(0.21,0.97), control: pt(-width*0.61,0.61))
        line(seam.applying(t),min(2.1,size*0.065),open ? 0xD7E585 : 0x769F50)
        var cap = Path()
        cap.move(to: pt(-0.12,-0.03))
        cap.addQuadCurve(to: pt(0.11,-0.04), control: pt(-0.02,-0.13))
        cap.addLine(to: pt(0.18,0.13))
        cap.addLine(to: pt(0.045,0.085))
        cap.addLine(to: pt(-0.04,0.17))
        cap.addLine(to: pt(-0.07,0.08))
        cap.closeSubpath()
        cel(cap.applying(t),0x78AC58,weight: min(1.8,size*0.06))
    }

    private mutating func peaBlossom(at base: CGPoint, scale: Double) {
        let t = CGAffineTransform(translationX:base.x,y:base.y).rotated(by:-0.24).scaledBy(x:scale,y:scale)
        var standard = Path()
        standard.move(to: .zero)
        standard.addCurve(to: pt(-19,-16),control1: pt(-14,-3),control2: pt(-24,-9))
        standard.addCurve(to: pt(-5,-20),control1: pt(-18,-24),control2: pt(-10,-26))
        standard.addCurve(to: pt(9,-20),control1: pt(0,-27),control2: pt(7,-27))
        standard.addQuadCurve(to: .zero,control: pt(15,-10))
        standard.closeSubpath()
        cel(standard.applying(t),0xFFF1D5,weight: 2.3*scale)
        var wing = Path()
        wing.move(to: pt(-14,-11))
        wing.addQuadCurve(to: pt(8,-9),control: pt(-6,-17))
        wing.addQuadCurve(to: .zero,control: pt(9,1))
        wing.addQuadCurve(to: pt(-14,-11),control: pt(-9,2))
        cel(wing.applying(t),0xF2D8CB,weight:1.6*scale)
        fill(Path(ellipseIn:CGRect(x:-5,y:-11,width:6,height:5)).applying(t),0xF2B95B)
    }

    mutating func peaPlanter() {
        var body = Path()
        body.move(to: pt(74,204))
        body.addLine(to: pt(83,241))
        body.addQuadCurve(to: pt(92,247),control:pt(84,246))
        body.addQuadCurve(to: pt(148,247),control:pt(119,253))
        body.addQuadCurve(to: pt(157,241),control:pt(155,246))
        body.addLine(to: pt(166,204))
        body.closeSubpath()
        cel(body,0xE69A70,weight:2.5,ink:0x684B3E)
        var rim = Path()
        rim.move(to: pt(70,201))
        rim.addCurve(to: pt(170,201),control1:pt(85,212),control2:pt(155,212))
        rim.addLine(to: pt(168,210))
        rim.addCurve(to: pt(72,210),control1:pt(153,221),control2:pt(86,221))
        rim.closeSubpath()
        cel(rim,0xF2AE7B,weight:2.5,ink:0x684B3E)
        var highlight = Path()
        highlight.move(to: pt(84,222))
        highlight.addLine(to: pt(87,234))
        line(highlight,3.4,0xFFD19C)
    }
}
