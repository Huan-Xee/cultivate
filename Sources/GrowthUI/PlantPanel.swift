import AppKit
import SwiftUI
import Combine
import GrowthCore

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PlantSurface: NSView {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    private var drawing: BotanicalDrawing
    private let host: NSHostingView<PlantCanvas>
    var openControls: (() -> Void)?
    var endGesture: (() -> Void)?
    private var startMouse: NSPoint?
    private var startOrigin: NSPoint = .zero
    private var potPressed = false
    private var dragged = false
    var potBounds: NSRect { drawing.potBounds.applying(PlantCanvas.transform(fitting: bounds.size)) }
    var holdingMouse: Bool { startMouse != nil }

    init(drawing: BotanicalDrawing, size: NSSize) {
        self.drawing = drawing
        host = NSHostingView(rootView: PlantCanvas(drawing: drawing))
        super.init(frame: NSRect(origin: .zero, size: size))
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("花盆，打开计时和收藏")
    }
    required init?(coder: NSCoder) { fatalError() }
    override func accessibilityPerformPress() -> Bool { openControls?(); return true }
    func update(_ new: BotanicalDrawing) {
        drawing = new
        host.rootView = PlantCanvas(drawing: new)
    }
    func potInScreenFrame(_ frame: NSRect) -> NSRect {
        let pot = drawing.potBounds.applying(PlantCanvas.transform(fitting: frame.size))
        return NSRect(x: frame.minX + pot.minX, y: frame.maxY - pot.maxY,
                      width: pot.width, height: pot.height)
    }

    private func drawingPoint(_ local: NSPoint) -> NSPoint {
        local.applying(PlantCanvas.transform(fitting: bounds.size).inverted())
    }

    func ink(at point: NSPoint) -> Bool { bounds.contains(point) && drawing.contains(drawingPoint(point)) }

    private func onPot(_ event: NSEvent) -> Bool {
        drawing.onPot(drawingPoint(convert(event.locationInWindow, from: nil)))
    }
    override func hitTest(_ point: NSPoint) -> NSView? {
        // The surface fills the panel. Drawing and hit testing use top-left coordinates.
        let local = convert(point, from: superview)
        return ink(at: local) ? self : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        startMouse = window?.convertPoint(toScreen: event.locationInWindow)
        startOrigin = window?.frame.origin ?? .zero
        potPressed = onPot(event)
        dragged = false
    }
    override func mouseDragged(with event: NSEvent) {
        guard let startMouse, let cursor = window?.convertPoint(toScreen: event.locationInWindow) else { return }
        let dx = cursor.x - startMouse.x, dy = cursor.y - startMouse.y
        guard dragged || hypot(dx, dy) >= 3 else { return }
        dragged = true
        window?.setFrameOrigin(NSPoint(x: startOrigin.x + dx, y: startOrigin.y + dy))
    }
    override func mouseUp(with event: NSEvent) {
        let open = potPressed && !dragged && onPot(event)
        startMouse = nil
        endGesture?()
        if open { openControls?() }
    }
}

@MainActor
final class PlantPanel: NSObject, NSWindowDelegate {
    let panel: NSPanel
    let surface: PlantSurface
    let controls: ControlsPanel
    private let preferences: DesktopPreferences
    private var subscription: AnyCancellable?
    private var scaleSubscription: AnyCancellable?
    private var zoomAnchor: (frame: NSRect, foot: NSPoint)?
    private var pointerTimer: Timer?
    private var lastPointer: NSPoint?
    private var drawnSpecies: Species
    private var drawnProgress: Double
    private var drawnPlanter: Planter

    init(model: GardenModel, preferences: DesktopPreferences) {
        let scale = preferences.scaleSettings
        controls = ControlsPanel(model: model, scaleSettings: scale)
        self.preferences = preferences
        drawnSpecies = model.garden.selected
        drawnProgress = model.garden.progress(of: drawnSpecies)
        drawnPlanter = model.garden.planter
        surface = PlantSurface(drawing: BotanicalDrawing(drawnSpecies, progress: drawnProgress, planter: drawnPlanter),
                               size: Self.canvasSize(at: scale.percent))
        panel = FloatingPanel(contentRect: surface.bounds, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
        super.init()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = surface
        panel.delegate = self
        panel.setAccessibilityTitle("生长 · 悬浮植物")
        applyLevel()
        restorePosition()
        surface.openControls = { [weak self] in self?.toggleControls() }
        surface.endGesture = { [weak self] in
            guard let self else { return }
            self.preferences.origin = self.panel.frame.origin
            self.refreshHitTesting()
        }
        subscription = model.$clock.sink { [weak self] clock in self?.updateDrawing(clock.garden) }
        scaleSubscription = scale.$percent.dropFirst().sink { [weak self] percent in self?.resize(to: percent) }
        if preferences.visible { show() }
    }

    private static func canvasSize(at percent: Int) -> NSSize {
        let scale = CGFloat(percent) / 100
        return NSSize(width: BotanicalDrawing.size.width * scale, height: BotanicalDrawing.size.height * scale)
    }

    private func resize(to percent: Int) {
        let oldFrame = panel.frame
        let oldPot = surface.potInScreenFrame(oldFrame)
        // Keep one screen-space anchor through a slider drag to avoid accumulating
        // WindowServer's rounding error. Moving the panel establishes a new anchor.
        let foot = zoomAnchor.flatMap { $0.frame == oldFrame ? $0.foot : nil }
            ?? NSPoint(x: oldPot.midX, y: oldPot.minY)
        var target = NSRect(origin: .zero, size: Self.canvasSize(at: percent))
        let scaledPot = surface.potInScreenFrame(target)
        target.origin = NSPoint(x: foot.x - scaledPot.midX, y: foot.y - scaledPot.minY)
        let center = NSPoint(x: oldPot.midX, y: oldPot.midY)
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? panel.screen {
            let visible = screen.visibleFrame
            target.origin.x = max(visible.minX, min(target.minX, visible.maxX - target.width))
            target.origin.y = max(visible.minY, min(target.minY, visible.maxY - target.height))
        }
        panel.setFrame(target, display: true)
        zoomAnchor = (panel.frame, foot)
        preferences.origin = panel.frame.origin
        controls.reposition()
        refreshHitTesting()
    }

    private func updateDrawing(_ garden: Garden) {
        let progress = garden.progress(of: garden.selected)
        let changedPot = drawnPlanter != garden.planter
        guard progress != drawnProgress || drawnSpecies != garden.selected || changedPot else { return }
        drawnProgress = progress
        drawnSpecies = garden.selected
        drawnPlanter = garden.planter
        surface.update(BotanicalDrawing(drawnSpecies, progress: drawnProgress, planter: drawnPlanter))
        if changedPot { controls.reposition() }
        refreshHitTesting()
    }

    func applyLevel() {
        panel.level = preferences.pinned ? .floating : .normal
        controls.level = panel.level
    }

    func windowDidMove(_ notification: Notification) { controls.reposition() }
    func windowDidChangeScreen(_ notification: Notification) { controls.reposition() }

    func restorePosition() {
        guard let main = NSScreen.main else { return }
        let size = panel.frame.size
        let origin = preferences.origin ?? NSPoint(x: main.visibleFrame.maxX - size.width - 8,
                                                   y: main.visibleFrame.minY + 8)
        let frame = NSRect(origin: origin, size: size)
        // Keep a graspable part of the pot on a connected display.
        zoomAnchor = nil
        let grip = surface.potInScreenFrame(frame).insetBy(dx: 10, dy: 5)
        if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(grip) }) {
            panel.setFrameOrigin(origin)
        } else {
            panel.setFrameOrigin(NSPoint(x: main.visibleFrame.maxX-size.width-8, y: main.visibleFrame.minY+8))
        }
    }

    func toggleVisibility() {
        preferences.visible.toggle()
        if preferences.visible { show() } else {
            controls.dismiss()
            panel.orderOut(nil)
            stopPointerTracking()
        }
    }

    private func show() {
        panel.orderFrontRegardless()
        refreshHitTesting()
        guard pointerTimer == nil else { return }
        // An ignored NSPanel can miss movement notifications over other apps.
        // Sampling the public cursor position also works over the desktop and
        // does not require Accessibility or Input Monitoring permission.
        let timer = Timer(timeInterval: 1.0 / 40, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let point = NSEvent.mouseLocation
                guard self.lastPointer != point else { return }
                self.lastPointer = point
                self.refreshHitTesting(at: point)
            }
        }
        timer.tolerance = 0.004
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
    }

    func refreshHitTesting(at screenPoint: NSPoint = NSEvent.mouseLocation) {
        guard panel.isVisible, !surface.holdingMouse else { return }
        let point = surface.convert(panel.convertPoint(fromScreen: screenPoint), from: nil)
        let ignore = !surface.ink(at: point)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }

    func toggleControls() {
        if controls.isVisible { controls.dismiss() }
        else { controls.show(beside: surface) }
    }

    private func stopPointerTracking() {
        pointerTimer?.invalidate()
        pointerTimer = nil
        lastPointer = nil
    }
    func shutdown() {
        if panel.isVisible { preferences.origin = panel.frame.origin }
        stopPointerTracking()
        controls.dismiss()
        panel.orderOut(nil)
    }
}
