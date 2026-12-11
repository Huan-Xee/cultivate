import AppKit
import SwiftUI

enum ShelfStyle: String, CaseIterable, Identifiable {
    case none, wood, island, sill, cloud
    var id: Self { self }
    var title: String {
        switch self {
        case .none: return "自由摆放"
        case .wood: return "胡桃木架"
        case .island: return "悬浮草岛"
        case .sill: return "白瓷窗台"
        case .cloud: return "云朵底座"
        }
    }
}

/// Work in screen coordinates, bottom row first. Reflow before reducing the user's requested scale.
struct ShelfLayout {
    let frame: CGRect
    let pots: [CGRect]
    let boards: [CGRect]

    init(count: Int, percent: Int, origin: CGPoint, desktop: CGRect) {
        precondition(count > 0)
        let requested = CGFloat(percent) / 100
        var best = CGFloat.zero, columns = 1
        for n in 1...count {
            let rows = (count + n - 1) / n
            let fit = min(requested, desktop.width / (CGFloat(n) * 240), desktop.height / (CGFloat(rows) * 286))
            if fit >= best { columns = n; best = fit }
        }
        let rows = (count + columns - 1) / columns
        let w = max(1, floor(240 * best)), h = max(1, floor(264 * best))
        // The bottom 14 drawing points are the transparent progress strip beneath the pot.
        let board = max(1, floor(22 * best))
        let overlap = (h * 14 / 264).rounded()
        let size = CGSize(width: w * CGFloat(columns), height: (board+h) * CGFloat(rows))
        let box = PlantWindowPlacement.clamped(CGRect(origin: origin, size: size), to: desktop)
        var panels: [CGRect] = [], bases: [CGRect] = []
        for row in 0..<rows {
            let y = box.minY + CGFloat(row) * (board+h)
            let number = min(columns, count - row*columns)
            let start = box.minX + floor((box.width - w*CGFloat(number)) / 2)
            bases.append(CGRect(x: start, y: y, width: w*CGFloat(number), height: board+overlap))
            for col in 0..<number {
                panels.append(CGRect(x: start + CGFloat(col)*w, y: y+board, width: w, height: h))
            }
        }
        frame = box
        pots = panels
        boards = bases
    }
}

struct PixelShelf: View {
    let style: ShelfStyle
    let count: Int
    private var width: Int { max(1, count) * 80 }
    private func bands(_ draw: (CGRect, Int) -> Void) {
        func band(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ hex: Int) {
            draw(CGRect(x: x, y: y, width: w, height: h), hex)
        }
        switch style {
        case .none: break
        case .wood, .sill:
            let dark = style == .wood ? 0x573D35 : 0x586580
            let shade = style == .wood ? 0x90593D : 0x90ACC0
            let base = style == .wood ? 0xC48A54 : 0xD9E6E7
            let edge = style == .wood ? 0xF2C681 : 0xFFFFF5
            band(2,0,width-4,6,dark)
            band(3,0,width-6,2,edge)
            band(3,2,width-6,2,base)
            band(4,4,width-8,1,shade)
            for x in [8,width-15] {
                band(x,6,7,2,dark); band(x+1,8,5,4,dark)
                band(x+2,6,3,5,shade); band(x+2,6,1,4,base)
            }
            for x in stride(from: 6, to: width-12, by: 19) {
                if style == .wood {
                    band(x,3,5,1,shade); band(x+7,2,2,1,edge)
                } else {
                    band(x+6,1,1,3,shade); band(x+7,1,1,2,base)
                }
            }
        case .island:
            band(3,0,width-6,3,0x365B54)
            band(4,0,width-8,1,0xB6D876)
            band(5,1,width-10,1,0x6EA969)
            for x in 0..<width-12 {
                let distance = min(x, width-13-x)
                let depth = min(8, min(distance/2+1, 3 + (x/4 * 7 + x/9) % 6))
                band(x+6,3,1,depth,0x624659)
                band(x+6,3,1,depth-1,(x/4).isMultiple(of: 2) ? 0x966359 : 0xB57753)
            }
            for x in stride(from: 12, to: width-10, by: 17) {
                band(x,2,2,5,0x408168); band(x+2,3,2,2,0x88BD5A); band(x,7,1,2,0x9ED76A)
            }
        case .cloud:
            band(5,1,width-10,4,0xD0E4F9)
            for x in stride(from: 3, to: width-10, by: 10) {
                let depth = 6 + (x/10 * 7) % 4
                band(x,3,13,depth-3,0xA2B7DE)
                band(x+2,depth,9,1,0xA2B7DE)
                band(x+4,depth+1,5,1,0xA2B7DE)
                band(x+1,2,11,depth-3,0xD8E8FF)
                band(x+3,depth-1,7,1,0xD8E8FF)
                band(x+1,2,12,2,0xFAFCFF)
                band(x+2,1,10,2,0xFAFCFF)
                band(x+4,0,6,1,0xFAFCFF)
            }
        }
    }
    var hitPath: CGPath {
        let path = CGMutablePath()
        bands { rect, _ in path.addRect(rect) }
        return path
    }
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / CGFloat(width), y: size.height / 12)
            bands { rect, hex in
                let color = Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255,
                                  blue: Double(hex & 255) / 255)
                ctx.fill(Path(rect), with: .color(color), style: FillStyle(antialiased: false))
            }
        }
    }
}

@MainActor
final class ShelfBoard: NSView {
    let panel: NSPanel
    private let host: NSHostingView<PixelShelf>
    private var start: CGPoint?
    private var offset = CGPoint.zero
    var holding: Bool { start != nil }
    var onDrag: ((CGPoint, CGPoint) -> Void)?
    var onEnd: (() -> Void)?
    var groupOrigin = CGPoint.zero
    private var avoidance = PointerAvoidance()
    private var hitPath = PixelShelf(style: .wood, count: 1).hitPath

    override var isOpaque: Bool { false }
    init() {
        host = NSHostingView(rootView: PixelShelf(style: .wood, count: 1))
        panel = FloatingPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
        super.init(frame: .zero)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        panel.contentView = self
    }
    required init?(coder: NSCoder) { fatalError() }
    func update(frame: CGRect, style: ShelfStyle, count: Int, origin: CGPoint) {
        groupOrigin = origin
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        host.frame = bounds
        if host.rootView.style != style || host.rootView.count != count {
            host.rootView = PixelShelf(style: style, count: count)
            hitPath = host.rootView.hitPath
        }
    }
    func sample(_ cursor: CGPoint, interaction: DesktopInteraction, locked: Bool) {
        guard !holding else { return }
        let frame = panel.frame
        let hit = !locked && frame.contains(cursor) && hitPath.contains(CGPoint(
            x: (cursor.x - frame.minX) / frame.width * CGFloat(80 * host.rootView.count),
            y: (frame.maxY - cursor.y) / frame.height * 12))
        let pass = avoidance.update(mode: interaction, overInk: hit, now: ProcessInfo.processInfo.systemUptime)
        if panel.ignoresMouseEvents != (!hit || pass) { panel.ignoresMouseEvents = !hit || pass }
        avoidance.apply(to: panel)
    }
    func close() { panel.orderOut(nil); panel.contentView = nil }
    override func hitTest(_ point: NSPoint) -> NSView? { self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        let mouse = panel.convertPoint(toScreen: event.locationInWindow)
        start = mouse
        offset = CGPoint(x: mouse.x-groupOrigin.x, y: mouse.y-groupOrigin.y)
    }
    override func mouseDragged(with event: NSEvent) {
        guard start != nil else { return }
        let p = panel.convertPoint(toScreen: event.locationInWindow)
        onDrag?(p, CGPoint(x: p.x-offset.x, y: p.y-offset.y))
    }
    override func mouseUp(with event: NSEvent) { start = nil; onEnd?() }
}

struct PointerAvoidance {
    private var entered: TimeInterval?
    private(set) var faded = false
    mutating func update(mode: DesktopInteraction, overInk: Bool, now: TimeInterval) -> Bool {
        if mode != .avoid || !overInk {
            entered = nil
            faded = false
        } else {
            if entered == nil { entered = now }
            faded = now - (entered ?? now) >= 0.65
        }
        return faded || mode == .passThrough
    }
    @MainActor func apply(to panel: NSPanel) {
        let target: CGFloat = faded ? 0.18 : 1
        guard panel.alphaValue != target else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { panel.alphaValue = target }
        else {
            let step: CGFloat = 0.115
            panel.alphaValue += min(step, max(-step, target - panel.alphaValue))
        }
    }
}
