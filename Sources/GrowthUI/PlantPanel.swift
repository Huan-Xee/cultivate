import AppKit
import SwiftUI
import Combine
import GrowthCore

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

enum PlantWindowPlacement {
    // Use the pointer's display during a drag so clamping cannot trap the plant on one monitor.
    static func screenIndex(for frame: CGRect, pointer: CGPoint?, screens: [CGRect]) -> Int? {
        if let pointer, let index = screens.firstIndex(where: { $0.contains(pointer) }) { return index }
        var bestIndex: Int?
        var bestArea: CGFloat = 0
        for (index, screen) in screens.enumerated() {
            let overlap = screen.intersection(frame)
            let area = overlap.width * overlap.height
            if !overlap.isNull && area > bestArea {
                bestArea = area
                bestIndex = index
            }
        }
        return bestIndex
    }

    static func fittedSize(_ size: CGSize, in desktop: CGRect) -> CGSize {
        let factor = min(1, desktop.width / size.width, desktop.height / size.height)
        return CGSize(width: min(desktop.width, (size.width * factor).rounded()),
                      height: min(desktop.height, (size.height * factor).rounded()))
    }

    static func clamped(_ frame: CGRect, to desktop: CGRect) -> CGRect {
        let x = min(max(frame.minX.rounded(), desktop.minX), desktop.maxX - frame.width)
        let y = min(max(frame.minY.rounded(), desktop.minY), desktop.maxY - frame.height)
        return CGRect(origin: CGPoint(x: x, y: y), size: frame.size)
    }
}

@MainActor
final class PlantSurface: NSView {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    private var drawing: BotanicalDrawing
    private let host: NSHostingView<PlantCanvas>
    private let indicator = PlantProgressIndicator()
    private var displaySubscription: AnyCancellable?
    var openControls: (() -> Void)?
    var tapSpecimen: (() -> Void)?
    var movePlant: ((_ pointer: NSPoint, _ grabFraction: NSPoint) -> Void)?
    var endGesture: (() -> Void)?
    private var startMouse: NSPoint?
    private var grabFraction: NSPoint = .zero
    private var potPressed = false
    private var specimenPressed = false
    private var dragged = false
    var potBounds: NSRect { drawing.potBounds.applying(PlantCanvas.transform(fitting: bounds.size)) }
    var holdingMouse: Bool { startMouse != nil }

    init(drawing: BotanicalDrawing, size: NSSize, progress: Double = 0,
         display: ProgressDisplayPreferences? = nil) {
        self.drawing = drawing
        host = NSHostingView(rootView: PlantCanvas(drawing: drawing))
        super.init(frame: NSRect(origin: .zero, size: size))
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        indicator.frame = bounds
        indicator.autoresizingMask = [.width, .height]
        indicator.setAccessibilityElement(false)
        addSubview(indicator)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("花盆，打开计时和收藏")
        updateIndicator(progress: progress, bar: display?.showBar ?? true, percent: display?.showPercent ?? true)
        if let display {
            displaySubscription = display.$showBar.combineLatest(display.$showPercent).sink { [weak self] bar, percent in
                guard let self else { return }
                self.updateIndicator(progress: self.indicator.progress, bar: bar, percent: percent)
            }
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func accessibilityPerformPress() -> Bool { openControls?(); return true }
    func update(_ new: BotanicalDrawing, progress: Double) {
        drawing = new
        host.rootView = PlantCanvas(drawing: new, glint: host.rootView.glint)
        updateIndicator(progress: progress, bar: indicator.showBar, percent: indicator.showPercent)
    }
    private func updateIndicator(progress: Double, bar: Bool, percent: Bool) {
        indicator.configure(progress: progress, showBar: bar, showPercent: percent)
        let label = bar || percent ? "当前植物成熟度 \(PlantProgressIndicator.percent(for: progress))%" : nil
        if accessibilityValue() as? String != label { setAccessibilityValue(label) }
    }
    func setGlint(_ frame: PlanterGlintFrame?) {
        guard host.rootView.glint != frame else { return }
        host.rootView.glint = frame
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
    func onGlazedPot(at point: NSPoint) -> Bool { bounds.contains(point) && drawing.onGlazedPot(drawingPoint(point)) }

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
        guard let window else { return }
        let pointer = window.convertPoint(toScreen: event.locationInWindow)
        startMouse = pointer
        grabFraction = NSPoint(x: (pointer.x - window.frame.minX) / window.frame.width,
                               y: (pointer.y - window.frame.minY) / window.frame.height)
        potPressed = onPot(event)
        specimenPressed = !potPressed && ink(at: convert(event.locationInWindow, from: nil))
        dragged = false
    }
    override func mouseDragged(with event: NSEvent) {
        guard let startMouse, let cursor = window?.convertPoint(toScreen: event.locationInWindow) else { return }
        let dx = cursor.x - startMouse.x, dy = cursor.y - startMouse.y
        guard dragged || hypot(dx, dy) >= 3 else { return }
        dragged = true
        movePlant?(cursor, grabFraction)
    }
    override func mouseUp(with event: NSEvent) {
        let click = startMouse != nil && !dragged
        let open = click && potPressed && onPot(event)
        let tap = click && specimenPressed && !onPot(event) && ink(at: convert(event.locationInWindow, from: nil))
        startMouse = nil
        endGesture?()
        if open { openControls?() }
        if tap { tapSpecimen?() }
    }
}

@MainActor
final class PlantPanel: NSObject, NSWindowDelegate {
    let panel: NSPanel
    let surface: PlantSurface
    let controls: ControlsPanel
    let keepsakes: PlantKeepsakeWindowController
    let cabinet: CabinetWindowController
    private let preferences: DesktopPreferences
    private var subscription: AnyCancellable?
    private var scaleSubscription: AnyCancellable?
    private var zoomAnchor: (frame: NSRect, foot: NSPoint)?
    private var pointerTimer: Timer?
    private var lastPointer: NSPoint?
    private var hover = PlanterHover()
    private var hoverHitRetries = 0
    private var drawnSpecies: Species
    private var drawnProgress: Double
    private var drawnPlanter: Planter
    private var wasRunning = false
    private var tramLightStart: TimeInterval?
    private var drawnLight = 0.0
    private var motionStart: TimeInterval?

    init(model: GardenModel, preferences: DesktopPreferences) {
        let scale = preferences.scaleSettings
        let keepsakes = PlantKeepsakeWindowController(model: model)
        self.keepsakes = keepsakes
        let cabinet = CabinetWindowController(model: model, showCard: keepsakes.show)
        self.cabinet = cabinet
        controls = ControlsPanel(model: model, scaleSettings: scale, onShowKeepsake: keepsakes.show,
                                 onOpenCabinet: cabinet.show)
        self.preferences = preferences
        drawnSpecies = model.garden.selected
        drawnProgress = model.garden.progress(of: drawnSpecies)
        drawnPlanter = model.garden.planter
        surface = PlantSurface(drawing: BotanicalDrawing(drawnSpecies, progress: drawnProgress, planter: drawnPlanter),
                               size: Self.canvasSize(at: scale.percent), progress: drawnProgress,
                               display: preferences.progressDisplay)
        panel = FloatingPanel(contentRect: surface.bounds, styleMask: [.borderless, .nonactivatingPanel],
                              backing: .buffered, defer: false)
        super.init()
        cabinet.onPlace = { [weak self] in
            guard let self, !self.preferences.visible else { return }
            self.toggleVisibility()
        }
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
        surface.movePlant = { [weak self] pointer, grab in self?.move(to: pointer, grab: grab) }
        surface.openControls = { [weak self] in self?.toggleControls() }
        surface.tapSpecimen = { [weak self] in self?.beginSpecimenMotion() }
        updateMatureAction()
        surface.endGesture = { [weak self] in
            guard let self else { return }
            self.preferences.origin = self.panel.frame.origin
            self.refreshHitTesting()
        }
        subscription = model.$clock.sink { [weak self] clock in self?.updateDrawing(clock) }
        scaleSubscription = scale.$percent.dropFirst().sink { [weak self] percent in self?.resize(to: percent) }
        if preferences.visible { show() }
    }

    private static func canvasSize(at percent: Int) -> NSSize {
        let scale = CGFloat(percent) / 100
        return NSSize(width: BotanicalDrawing.size.width * scale, height: BotanicalDrawing.size.height * scale)
    }

    private func screen(for frame: NSRect, pointer: NSPoint? = nil) -> NSScreen? {
        let screens = NSScreen.screens
        let index = PlantWindowPlacement.screenIndex(for: frame, pointer: pointer, screens: screens.map(\.frame))
        return index.map { screens[$0] }
    }

    private func move(to pointer: NSPoint, grab: NSPoint) {
        guard let desktop = screen(for: panel.frame, pointer: pointer)?.visibleFrame else { return }
        let size = PlantWindowPlacement.fittedSize(Self.canvasSize(at: preferences.scaleSettings.percent), in: desktop)
        let origin = NSPoint(x: pointer.x - grab.x * size.width, y: pointer.y - grab.y * size.height)
        let target = PlantWindowPlacement.clamped(NSRect(origin: origin, size: size), to: desktop)
        if panel.frame != target {
            zoomAnchor = nil
            panel.setFrame(target, display: true)
        }
    }

    private func resize(to percent: Int) {
        let oldFrame = panel.frame
        let oldPot = surface.potInScreenFrame(oldFrame)
        // Keep one screen-space anchor through a slider drag to avoid accumulating
        // WindowServer's rounding error. Moving the panel establishes a new anchor.
        let foot = zoomAnchor.flatMap { $0.frame == oldFrame ? $0.foot : nil }
            ?? NSPoint(x: oldPot.midX, y: oldPot.minY)
        let center = NSPoint(x: oldPot.midX, y: oldPot.midY)
        guard let desktop = (screen(for: oldFrame, pointer: center) ?? NSScreen.main)?.visibleFrame else { return }
        var target = NSRect(origin: .zero, size: PlantWindowPlacement.fittedSize(Self.canvasSize(at: percent), in: desktop))
        let scaledPot = surface.potInScreenFrame(target)
        target.origin = NSPoint(x: foot.x - scaledPot.midX, y: foot.y - scaledPot.minY)
        panel.setFrame(PlantWindowPlacement.clamped(target, to: desktop), display: true)
        zoomAnchor = (panel.frame, foot)
        preferences.origin = panel.frame.origin
        controls.reposition()
        synchronizeHover()
    }

    private func updateDrawing(_ clock: GardenClock) {
        let garden = clock.garden
        let progress = garden.progress(of: garden.selected)
        let changedPot = drawnPlanter != garden.planter
        if garden.selected == .lastTram, progress == 1, let elapsed = garden.active?.elapsed,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            if clock.running && !wasRunning { tramLightStart = elapsed }
            if let start = tramLightStart, elapsed - start >= 1.6 { tramLightStart = nil }
        } else {
            tramLightStart = nil
        }
        wasRunning = clock.running
        let light = tramLightStart.map { 1 - ease((garden.active?.elapsed ?? 0) - $0, 0.2, 1.6) } ?? 0
        guard progress != drawnProgress || drawnSpecies != garden.selected || changedPot || light != drawnLight else { return }
        let maturityChanged = (drawnProgress >= 1) != (progress >= 1)
        if garden.selected != drawnSpecies || progress < 1 || changedPot { motionStart = nil }
        drawnLight = light
        drawnProgress = progress
        drawnSpecies = garden.selected
        drawnPlanter = garden.planter
        if maturityChanged { updateMatureAction() }
        renderSpecimen()
        if changedPot {
            controls.reposition()
            synchronizeHover()
        } else {
            refreshHitTesting()
        }
    }

    private func updateMatureAction() {
        let action = NSAccessibilityCustomAction(name: "播放成熟动作") { [weak self] in
            self?.beginSpecimenMotion() ?? false
        }
        surface.setAccessibilityCustomActions(drawnProgress >= 1 ? [action] : [])
    }

    @discardableResult
    private func beginSpecimenMotion() -> Bool {
        guard panel.isVisible, drawnProgress >= 1, motionStart == nil,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return false }
        motionStart = ProcessInfo.processInfo.systemUptime
        return true
    }

    private func renderSpecimen() {
        var motion = SpecimenMotion()
        if let start = motionStart {
            let duration = drawnSpecies == .lastTram ? 2.8 : (drawnSpecies == .moonDig ? 2.0 : 1.5)
            let phase = (ProcessInfo.processInfo.systemUptime - start) / duration
            if phase >= 1 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                motionStart = nil
            } else {
                motion.phase = phase
            }
        }
        let drawing = BotanicalDrawing(drawnSpecies, progress: drawnProgress, planter: drawnPlanter,
                                       tramLight: drawnLight, motion: motion)
        surface.update(drawing, progress: drawnProgress)
    }

    func applyLevel() {
        panel.level = preferences.pinned ? .floating : .normal
        controls.level = panel.level
    }

    func windowDidMove(_ notification: Notification) {
        controls.reposition()
        synchronizeHover()
    }
    func windowDidChangeScreen(_ notification: Notification) { controls.reposition() }

    func restorePosition() {
        guard let main = NSScreen.main else { return }
        let saved = preferences.origin.map { NSRect(origin: $0, size: panel.frame.size) }
        let previousScreen = saved.flatMap { screen(for: $0) }
        let desktop = (previousScreen ?? main).visibleFrame
        let size = PlantWindowPlacement.fittedSize(Self.canvasSize(at: preferences.scaleSettings.percent), in: desktop)
        let corner = NSPoint(x: desktop.maxX - size.width - 8, y: desktop.minY + 8)
        let origin = previousScreen == nil ? corner : saved?.origin ?? corner
        let target = PlantWindowPlacement.clamped(NSRect(origin: origin, size: size), to: desktop)
        zoomAnchor = nil
        if panel.frame != target { panel.setFrame(target, display: true) }
        preferences.origin = panel.frame.origin
        controls.reposition()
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
        resumePointerTracking()
    }

    func resumePointerTracking() {
        guard panel.isVisible, pointerTimer == nil else { return }
        synchronizeHover()
        // An ignored NSPanel can miss movement notifications over other apps.
        // Sampling the public cursor position also works over the desktop and
        // does not require Accessibility or Input Monitoring permission.
        let timer = Timer(timeInterval: 1.0 / 40, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.samplePointer() }
        }
        timer.tolerance = 0.004
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
    }

    private func isOverGlaze(at screenPoint: NSPoint) -> Bool {
        guard panel.isVisible, drawnPlanter != .terracotta else { return false }
        let point = surface.convert(panel.convertPoint(fromScreen: screenPoint), from: nil)
        return surface.onGlazedPot(at: point)
    }

    private func synchronizeHover() {
        // Moving a pot under a stationary pointer is not a new entry.
        let pointer = NSEvent.mouseLocation
        refreshHitTesting(at: pointer)
        lastPointer = pointer
        hoverHitRetries = 0
        hover.reset(overPot: isOverGlaze(at: pointer))
        surface.setGlint(nil)
    }

    private func samplePointer() {
        let pointer = NSEvent.mouseLocation
        if motionStart != nil {
            renderSpecimen()
            refreshHitTesting(at: pointer)
        }
        let moved = lastPointer != pointer
        guard moved || hoverHitRetries > 0 || hover.isPlaying else { return }
        if moved {
            lastPointer = pointer
            refreshHitTesting(at: pointer)
        }
        guard drawnPlanter != .terracotta else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if NSEvent.pressedMouseButtons != 0 {
            hoverHitRetries = 0
            hover.reset(overPot: isOverGlaze(at: pointer))
        } else if moved || hoverHitRetries > 0 || reduceMotion {
            let onGlaze = isOverGlaze(at: pointer)
            let inFront = onGlaze && NSWindow.windowNumber(at: pointer, belowWindowWithWindowNumber: 0) == panel.windowNumber
            // WindowServer may still report the window underneath immediately
            // after click-through switches off. Confirm for up to 150 ms even
            // when the pointer has already stopped, while respecting occlusion.
            if onGlaze && !inFront && !reduceMotion {
                hoverHitRetries = moved ? 6 : max(0, hoverHitRetries - 1)
            } else {
                hoverHitRetries = 0
            }
            hover.updatePointer(overPot: inFront, planter: drawnPlanter, at: now, reduceMotion: reduceMotion)
        }
        surface.setGlint(hover.progress(at: now).map { PlanterGlintFrame(planter: drawnPlanter, progress: $0) })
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

    func stopPointerTracking() {
        pointerTimer?.invalidate()
        pointerTimer = nil
        lastPointer = nil
        hoverHitRetries = 0
        hover.reset(overPot: false)
        surface.setGlint(nil)
        if motionStart != nil {
            motionStart = nil
            renderSpecimen()
        }
    }
    func shutdown() {
        if panel.isVisible { preferences.origin = panel.frame.origin }
        stopPointerTracking()
        controls.dismiss()
        keepsakes.window?.close()
        cabinet.window?.close()
        panel.orderOut(nil)
    }
}
