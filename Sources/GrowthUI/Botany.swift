import SwiftUI
import GrowthCore

private typealias P = CGPoint
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

private func ink(_ hex: UInt32) -> Color {
    Color(.sRGB, red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
          blue: Double(hex & 255) / 255, opacity: 1)
}

func ease(_ value: Double, _ start: Double, _ end: Double) -> Double {
    let t = min(1, max(0, (value - start) / (end - start)))
    return t * t * (3 - 2 * t)
}

struct BotanicalDrawing {
    static let size = CGSize(width: 240, height: 264)
    private struct Mark {
        let path: Path
        let paint: GraphicsContext.Shading
    }
    private var marks = [Mark]()
    private var potStart = 0
    private let pixelated: Bool

    init(_ species: Species, progress: Double) {
        let p = pow(min(1, max(0, progress)), 0.60)
        // The lip has a back half behind the stem and a front half on top.
        pixelated = species == .strawberry || species == .tulip
        if pixelated {
            pixelSoilAndSeed(p)
        } else {
            oval(70, 190, 100, 23, 0xD88D69, 0xB2644E)
            oval(75, 193, 90, 16, 0x674939, 0x8B6650)
            seed(species, p)
        }
        switch species {
        case .pothos: pothos(p)
        case .cactus: cactus(p)
        case .sunflower: sunflower(p)
        case .strawberry: strawberry(p)
        case .fern: fern(p)
        case .pea: pea(p)
        case .tulip: tulip(p)
        }
        potStart = marks.count
        switch species {
        case .strawberry, .tulip: pixelPlanter()
        case .fern: fernPlanter()
        case .pea: peaPlanter()
        default: planter()
        }
    }

    func draw(in context: GraphicsContext) {
        for mark in marks {
            context.fill(mark.path, with: mark.paint, style: FillStyle(antialiased: !pixelated))
        }
    }

    func contains(_ point: CGPoint) -> Bool {
        marks.reversed().contains { $0.path.contains(point) }
    }

    var potBounds: CGRect {
        marks[potStart...].reduce(marks[0].path.cgPath.boundingBoxOfPath) { bounds, mark in
            bounds.union(mark.path.cgPath.boundingBoxOfPath)
        }
    }

    func onPot(_ point: CGPoint) -> Bool {
        marks[potStart...].contains { $0.path.contains(point) } || marks[0].path.contains(point)
    }

    mutating func fill(_ path: Path, _ a: UInt32, _ b: UInt32? = nil) {
        if let b {
            let box = path.boundingRect
            gradient(path, colors: [a, b], from: pt(box.minX, box.minY), to: pt(box.maxX, box.maxY))
        } else {
            marks.append(Mark(path: path, paint: .color(ink(a))))
        }
    }

    mutating func gradient(_ path: Path, colors: [UInt32], from: CGPoint, to: CGPoint) {
        let paint = GraphicsContext.Shading.linearGradient(Gradient(colors: colors.map(ink)), startPoint: from, endPoint: to)
        marks.append(Mark(path: path, paint: paint))
    }

    mutating func line(_ path: Path, _ width: CGFloat, _ color: UInt32) {
        guard width > 0 else { return }
        fill(path.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)), color)
    }

    mutating func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ a: UInt32, _ b: UInt32? = nil) {
        guard w > 0, h > 0 else { return }
        fill(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), a, b)
    }

    private mutating func seed(_ species: Species, _ p: Double) {
        let s = 1 - 0.78 * ease(p, 0.03, 0.4)
        var shape = Path()
        shape.move(to: pt(-8, 0))
        shape.addQuadCurve(to: pt(5, -10), control: pt(-9, -7))
        shape.addQuadCurve(to: pt(9, -1), control: pt(12, -9))
        shape.addQuadCurve(to: pt(-8, 0), control: pt(2, 6))
        let t = CGAffineTransform(translationX: 120, y: 199).scaledBy(x: s, y: s)
        fill(shape.applying(t), species == .sunflower ? 0x584537 : 0xB19157, 0x866342)
        var seam = Path()
        seam.move(to: pt(-5, 0))
        seam.addQuadCurve(to: pt(5, -7), control: pt(1, -1))
        line(seam.applying(t), 1.2 * s, 0xE1CF97)
    }

    private mutating func planter() {
        var body = Path()
        body.move(to: pt(74, 205))
        body.addLine(to: pt(84, 242))
        body.addQuadCurve(to: pt(92, 248), control: pt(85, 247))
        body.addQuadCurve(to: pt(148, 248), control: pt(120, 254))
        body.addQuadCurve(to: pt(156, 242), control: pt(155, 247))
        body.addLine(to: pt(166, 205))
        body.closeSubpath()
        fill(body, 0xF2BE99, 0xBB755F)

        var rim = Path()
        rim.move(to: pt(70, 201))
        rim.addCurve(to: pt(170, 201), control1: pt(81, 214), control2: pt(158, 214))
        rim.addLine(to: pt(168, 210))
        rim.addCurve(to: pt(72, 210), control1: pt(158, 222), control2: pt(83, 222))
        rim.closeSubpath()
        fill(rim, 0xF5C6A6, 0xCC896C)

        // A small unglazed botanical maker's mark.
        var stamp = Path()
        stamp.move(to: pt(119, 238))
        stamp.addQuadCurve(to: pt(124, 225), control: pt(120, 232))
        stamp.move(to: pt(120, 233))
        stamp.addQuadCurve(to: pt(115, 227), control: pt(115, 233))
        stamp.addQuadCurve(to: pt(120, 233), control: pt(120, 228))
        stamp.move(to: pt(122, 229))
        stamp.addQuadCurve(to: pt(128, 224), control: pt(122, 225))
        stamp.addQuadCurve(to: pt(122, 229), control: pt(127, 229))
        line(stamp, 1.15, 0xAA7057)
    }

    // A quadratic Bézier evaluated and split at t keeps the growing tip and
    // each leaf attachment on exactly the same curve at every frame.
    func point(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ t: Double) -> CGPoint {
        let u = 1 - t
        return pt(u*u*a.x + 2*u*t*b.x + t*t*c.x, u*u*a.y + 2*u*t*b.y + t*t*c.y)
    }

    mutating func stem(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ t: Double, width: Double, color: UInt32) {
        guard t > 0 else { return }
        var path = Path()
        path.move(to: a)
        path.addQuadCurve(to: point(a,b,c,t), control: pt(a.x + (b.x-a.x)*t, a.y + (b.y-a.y)*t))
        line(path, width, color)
    }

    private mutating func pothos(_ p: Double) {
        let root = pt(120, 199)
        let vines: [(P, P, Double, [(Double, Double, Double)])] = [
            (pt(73, 156), pt(54, 108), ease(p, 0.23, 0.95),
             [(0.32, -1.95, 33), (0.60, 0.39, 36), (0.86, -1.38, 36)]),
            (pt(156, 130), pt(124, 50), min(1, p * 1.22),
             [(0.14, -1.69, 42), (0.31, 1.63, 48), (0.49, -1.25, 45),
              (0.65, 1.35, 42), (0.81, -1.05, 39), (0.96, 0.64, 31)])
        ]
        for (bend, tip, t, nodes) in vines {
            stem(root, bend, tip, t, width: 1.4 + p*2.5, color: 0x618661)
            for (i, node) in nodes.enumerated() where t >= node.0 {
                let g = ease(p, vineArrival(node.0, tip: tip), min(1, vineArrival(node.0, tip: tip) + 0.28))
                let start = point(root, bend, tip, node.0)
                let end = pt(start.x + sin(node.1)*8*g, start.y - 5*g)
                stem(start, pt(start.x, end.y), end, g, width: 1.6*g, color: 0x76946A)
                leaf(at: end, length: node.2*g, angle: node.1*g, width: 0.45,
                     light: i.isMultiple(of: 2) ? 0xA5BD81 : 0x89AD7B,
                     dark: i.isMultiple(of: 2) ? 0x528365 : 0x47775D, heart: true)
            }
        }
    }

    private func vineArrival(_ position: Double, tip: P) -> Double {
        if tip.x > 100 { return position / 1.22 }
        // Invert smoothstep so the leaf starts precisely as the side vine reaches it.
        return 0.23 + 0.72 * (0.5 - sin(asin(1 - 2*position)/3))
    }

    private mutating func leaf(at base: P, length l: Double, angle: Double, width: Double,
                               light: UInt32, dark: UInt32, heart: Bool) {
        guard l > 0.01 else { return }
        let w = l*width
        let t = CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angle)
        var leaf = Path()
        leaf.move(to: .zero)
        leaf.addCurve(to: pt(0, -l), control1: pt(-w*1.4, heart ? l*0.36 : -l*0.22),
                      control2: pt(-w, -l*0.64))
        leaf.addCurve(to: .zero, control1: pt(w*0.7, -l*0.70),
                      control2: pt(w*1.4, heart ? l*0.2 : -l*0.24))
        fill(leaf.applying(t), light, dark)
        var vein = Path()
        vein.move(to: .zero)
        vein.addQuadCurve(to: pt(0, -l*0.9), control: pt(-w*0.19, -l*0.48))
        for i in 1...2 {
            let y = -l*(0.16 + Double(i)*0.16)
            vein.move(to: pt(-w*0.08, y))
            vein.addQuadCurve(to: pt(-w*0.60, y-l*0.15), control: pt(-w*0.35, y-l*0.04))
        }
        line(vein.applying(t), min(1.2, l*0.028), 0xC0D0A0)
    }
}

struct PlantCanvas: View {
    let drawing: BotanicalDrawing
    var body: some View {
        Canvas { context, size in
            let canvas = BotanicalDrawing.size
            let scale = min(size.width/canvas.width, size.height/canvas.height)
            var ctx = context
            ctx.translateBy(x: (size.width-canvas.width*scale)/2, y: (size.height-canvas.height*scale)/2)
            ctx.scaleBy(x: scale, y: scale)
            drawing.draw(in: ctx)
        }
        .accessibilityHidden(true)
    }
}

private extension BotanicalDrawing {
    mutating func cactus(_ p: Double) {
        let main = min(1, p / 0.70)
        let root = pt(120, 199)
        let left = ease(p, 0.24, 0.80)
        let right = ease(p, 0.34, 0.86)
        let leftBase = pt(root.x - 10*main, root.y - 43*main)
        let rightBase = pt(root.x + 12*main, root.y - 52*main)
        pad(at: leftBase, height: 55*left, width: 18*left, angle: -0.75*left)
        pad(at: rightBase, height: 64*right, width: 19*right, angle: 0.59*right)
        let leftEnd = pt(leftBase.x - 52*left*sin(0.75*left), leftBase.y - 52*left*cos(0.75*left))
        let small = ease(p, 0.58, 0.94)
        pad(at: leftEnd, height: 30*small, width: 10*small, angle: -0.22)
        pad(at: root, height: 84*main, width: 25*main, angle: -0.05*main)
        let rightEnd = pt(rightBase.x + 60*right*sin(0.59*right), rightBase.y - 60*right*cos(0.59*right))
        let crown = ease(p, 0.68, 0.97)
        pad(at: rightEnd, height: 33*crown, width: 12*crown, angle: 0.28)
        let flower = ease(p, 0.78, 1)
        let blossom = pt(rightEnd.x + sin(0.28)*32*crown, rightEnd.y - cos(0.28)*32*crown)
        for i in -2...2 {
            petal(at: blossom, length: (16 - Double(abs(i)))*flower, width: 4.7*flower,
                  angle: Double(i)*0.44, light: 0xEAA4A0, dark: 0xB75C6A)
        }
        oval(blossom.x - 2.7*flower, blossom.y - 3.3*flower, 5.4*flower, 4*flower, 0xF3C36B)
    }

    mutating func pad(at base: P, height h: Double, width w: Double, angle: Double) {
        guard h > 0.01 else { return }
        let t = CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angle)
        var outline = Path()
        outline.move(to: .zero)
        outline.addCurve(to: pt(-w, -h*0.65), control1: pt(-w*0.55, -h*0.02), control2: pt(-w*1.1, -h*0.35))
        outline.addCurve(to: pt(w, -h*0.65), control1: pt(-w, -h*1.12), control2: pt(w*0.95, -h*1.12))
        outline.addCurve(to: .zero, control1: pt(w*1.05, -h*0.4), control2: pt(w*0.53, -h*0.04))
        fill(outline.applying(t), 0x9DB99A, 0x4F806C)
        for x in [-0.48, 0.25] {
            var ridge = Path()
            ridge.move(to: pt(0, -h*0.08))
            ridge.addQuadCurve(to: pt(x*w*0.6, -h*0.94), control: pt(x*w*1.7, -h*0.57))
            line(ridge.applying(t), min(1.2, w*0.06), 0xA8C3A1)
        }
        let r = min(1.55, w*0.075)
        for row in 0..<4 {
            for col in -1...1 {
                let x = Double(col)*w*(row == 0 ? 0.30 : 0.52)
                let y = -h*(0.23 + Double(row)*0.18 + (col == 0 ? 0.065 : 0))
                let dot = CGRect(x: x-r, y: y-r, width: r*2, height: r*2)
                fill(Path(ellipseIn: dot).applying(t), 0xD7D7AE)
                var spine = Path()
                spine.move(to: pt(x-r*1.25, y-r*1.8))
                spine.addLine(to: pt(x, y))
                spine.addLine(to: pt(x+r*1.7, y-r*1.4))
                line(spine.applying(t), r*0.51, 0xEAE1BD)
            }
        }
    }

    mutating func sunflower(_ p: Double) {
        let root = pt(120, 200), bend = pt(104, 126), top = pt(132, 64)
        let g = min(1, p/0.83)
        let tip = point(root, bend, top, g)
        stem(root, bend, top, g, width: 1.5 + 2.8*p, color: 0x728557)
        for (node, angle, length) in [(0.22, -1.72, 48.0), (0.43, 1.49, 48.0), (0.65, -1.13, 35.0)] {
            let l = ease(p, node*0.83, node*0.83 + 0.26)
            let joint = point(root, bend, top, node)
            let base = pt(joint.x + sin(angle)*9*l, joint.y - 6*l)
            stem(joint, pt(joint.x, base.y), base, l, width: 2*l, color: 0x75895B)
            leaf(at: base, length: length*l, angle: angle*l, width: 0.40,
                 light: 0xA2AE74, dark: 0x58805C, heart: false)
        }
        let bud = ease(p, 0.46, 0.80), open = ease(p, 0.64, 1.0)
        let center = pt(tip.x, tip.y - 6*bud)
        oval(center.x-8*bud, center.y-9*bud, 16*bud, 17*bud, 0x91A272, 0x667E55)
        for layer in 0...1 {
            for i in 0..<13 {
                let rotation = Double(i)*2*Double.pi/13 + Double(layer)*Double.pi/13
                let angle = atan2(sin(rotation), cos(rotation)) * (0.18 + 0.82*open)
                let radius = (layer == 0 ? 8.0 : 6.0)*open
                let base = pt(center.x + sin(angle)*radius, center.y - cos(angle)*radius)
                petal(at: base, length: (layer == 0 ? 26 : 23)*open, width: 5.6*open,
                      angle: angle, light: layer == 0 ? 0xF2BA54 : 0xFFE292,
                      dark: layer == 0 ? 0xD68A3D : 0xE6A943)
            }
        }
        let disk = 10.3*open
        oval(center.x-disk, center.y-disk, disk*2, disk*2, 0xA07946, 0x684933)
        for i in 0..<28 {
            let phi = Double(i)*2.39996
            let r = sqrt((Double(i)+0.5)/28)*disk*0.86
            oval(center.x+cos(phi)*r-open*0.65, center.y+sin(phi)*r-open*0.65,
                 1.3*open, 1.3*open, 0xCDAB6A)
        }
    }

    mutating func petal(at base: P, length l: Double, width w: Double, angle: Double,
                        light: UInt32, dark: UInt32) {
        guard l > 0.01 else { return }
        var shape = Path()
        shape.move(to: .zero)
        shape.addCurve(to: pt(0, -l), control1: pt(-w, -l*0.15), control2: pt(-w*1.35, -l*0.78))
        shape.addCurve(to: .zero, control1: pt(w*1.4, -l*0.67), control2: pt(w, -l*0.18))
        fill(shape.applying(CGAffineTransform(translationX: base.x, y: base.y).rotated(by: angle)), light, dark)
    }
}
