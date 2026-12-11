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
    private var effectHost: NSHostingView<GardenEffectView>?
    private(set) var playing: GardenEffect?
    private var stopEffect: Task<Void, Never>?

    func play(_ effect: GardenEffect, progress: Double) {
        clearEffect()
        var visitor: GardenVisitor?, secret: GardenSecret?, planter: Planter?
        switch effect {
        case .visitor(let v): visitor = v
        case .secret(let s): secret = s
        case .planter(let p): planter = p
        }
        let view = GardenEffectView(visitor: visitor, secret: secret, planter: planter, progress: progress)
        let layer = NSHostingView(rootView: view)
        layer.sizingOptions = []
        layer.frame = bounds
        layer.autoresizingMask = [.width, .height]
        addSubview(layer, positioned: .below, relativeTo: indicator)
        effectHost = layer
        playing = effect
        stopEffect = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(effect.duration)) } catch { return }
            self?.clearEffect()
        }
    }
    func clearEffect() {
        stopEffect?.cancel()
        stopEffect = nil
        playing = nil
        effectHost?.removeFromSuperview()
        effectHost = nil
    }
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
         display: ProgressDisplayPreferences? = nil, showsProgress: Bool = true) {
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
        updateIndicator(progress: progress, bar: display?.showBar ?? showsProgress, percent: display?.showPercent ?? showsProgress)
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


// Both the timer pot and the display pots use the same drawing, hit tests, gestures and bounds.
@MainActor
final class DesktopPotWindow: NSObject, NSWindowDelegate {
    let panel: NSPanel
    let surface: PlantSurface
    var onFrameChanged: (() -> Void)?
    var onPositionSaved: ((CGPoint) -> Void)?
    private let scale: PlantScaleSettings
    private let desktopPreferences: ProgressDisplayPreferences
    private var avoidance = PointerAvoidance()
    var dragGroup: ((CGPoint, CGPoint) -> Void)?
    var groupDragEnded: (() -> Void)?
    var onSecretTap: (() -> Void)?
    var secret: GardenSecret? {
        guard drawnProgress >= 1 else { return nil }
        return GardenSecret.match(drawnSpecies, variant, drawnPlanter)
    }
    var progress: Double { drawnProgress }
    func positionInGroup(_ frame: CGRect) {
        zoomAnchor = nil
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }
    private var zoomAnchor: (frame: NSRect, foot: NSPoint)?
    private var night: Bool
    private var variant: PlantVariant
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


    init(species: Species, variant: PlantVariant, planter: Planter, progress: Double,
         preferences: DesktopPreferences, night: Bool, isPrimary: Bool) {
        desktopPreferences = preferences.progressDisplay
        scale = preferences.scaleSettings
        self.night = night
        self.variant = variant
        drawnSpecies = species
        drawnPlanter = planter
        drawnProgress = progress
        let drawing = BotanicalDrawing(species, progress: progress, planter: planter, variant: variant, night: night)
        surface = PlantSurface(drawing: drawing, size: Self.canvasSize(at: scale.percent), progress: progress,
                               display: isPrimary ? preferences.progressDisplay : nil, showsProgress: isPrimary)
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

        panel.level = preferences.pinned ? .floating : .normal
        panel.setAccessibilityTitle(isPrimary ? "生长 · 悬浮植物" : "展示盆 · " + species.name)
        if !isPrimary { surface.setAccessibilityLabel(species.name + "，打开展示盆菜单") }
        surface.movePlant = { [weak self] pointer, grab in self?.move(to: pointer, grab: grab) }
        surface.tapSpecimen = { [weak self] in
            self?.beginSpecimenMotion()
            self?.onSecretTap?()
        }
        updateMatureAction()
        surface.endGesture = { [weak self] in
            guard let self else { return }
            if self.desktopPreferences.shelf == .none { self.onPositionSaved?(self.panel.frame.origin) }
            else { self.groupDragEnded?() }
            self.refreshHitTesting()
        }
    }

    func setNight(_ value: Bool) {
        guard night != value else { return }
        night = value
        renderSpecimen()
        refreshHitTesting()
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
        guard !desktopPreferences.locked else { return }
        if desktopPreferences.shelf != .none {
            dragGroup?(pointer, grab)
            return
        }
        guard let desktop = screen(for: panel.frame, pointer: pointer)?.visibleFrame else { return }
        let size = PlantWindowPlacement.fittedSize(Self.canvasSize(at: scale.percent), in: desktop)
        let origin = NSPoint(x: pointer.x - grab.x * size.width, y: pointer.y - grab.y * size.height)
        let target = PlantWindowPlacement.clamped(NSRect(origin: origin, size: size), to: desktop)
        if panel.frame != target {
            zoomAnchor = nil
            panel.setFrame(target, display: true)
        }
    }

    func resize(to percent: Int) {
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
        onPositionSaved?(panel.frame.origin)
        onFrameChanged?()
        synchronizeHover()
    }

    func updateDrawing(_ clock: GardenClock) {
        let garden = clock.garden
        let progress = garden.progress(of: garden.selected)
        let changedPot = drawnPlanter != garden.planter
        let appearance = garden.variant(for: garden.selected)
        if garden.selected == .lastTram, progress == 1, let elapsed = garden.active?.elapsed,
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            if clock.running && !wasRunning { tramLightStart = elapsed }
            if let start = tramLightStart, elapsed - start >= 1.6 { tramLightStart = nil }
        } else {
            tramLightStart = nil
        }
        if case .planter = surface.playing, !clock.running { surface.clearEffect() }
        if changedPot || drawnSpecies != garden.selected || appearance != variant || progress < drawnProgress {
            surface.clearEffect()
        }
        wasRunning = clock.running
        let light = tramLightStart.map { 1 - ease((garden.active?.elapsed ?? 0) - $0, 0.2, 1.6) } ?? 0
        guard progress != drawnProgress || drawnSpecies != garden.selected || changedPot || appearance != variant || light != drawnLight else { return }
        let maturityChanged = (drawnProgress >= 1) != (progress >= 1)
        if garden.selected != drawnSpecies || progress < 1 || changedPot { motionStart = nil }
        variant = appearance
        drawnLight = light
        drawnProgress = progress
        drawnSpecies = garden.selected
        drawnPlanter = garden.planter
        if maturityChanged { updateMatureAction() }
        renderSpecimen()
        if changedPot {
            onFrameChanged?()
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
                                       tramLight: drawnLight, motion: motion, variant: variant, night: night)
        surface.update(drawing, progress: drawnProgress)
    }


    func windowDidMove(_ notification: Notification) {
        onFrameChanged?()
        synchronizeHover()
    }
    func windowDidChangeScreen(_ notification: Notification) { onFrameChanged?() }

    func restorePosition(_ origin: CGPoint?, avoiding occupied: [CGRect] = []) {
        guard let main = NSScreen.main else { return }
        let previous = origin.flatMap { screen(for: CGRect(origin: $0, size: panel.frame.size)) }
        let desktop = (previous ?? main).visibleFrame
        let size = PlantWindowPlacement.fittedSize(Self.canvasSize(at: scale.percent), in: desktop)
        let fallback = CGPoint(x: desktop.maxX - size.width - 8, y: desktop.minY + 8)
        var target = NSRect(origin: previous == nil ? fallback : origin ?? fallback, size: size)
        if previous == nil && !occupied.isEmpty {
            let columns = max(1, Int(desktop.width / size.width))
            let rows = max(1, Int(desktop.height / size.height))
            for slot in 0..<(columns * rows) {
                target.origin = CGPoint(x: fallback.x - CGFloat(slot % columns) * size.width,
                                        y: fallback.y + CGFloat(slot / columns) * size.height)
                if !occupied.contains(where: { $0.intersects(target.insetBy(dx: 10, dy: 10)) }) { break }
            }
        }
        zoomAnchor = nil
        let clamped = PlantWindowPlacement.clamped(target, to: desktop)
        if panel.frame != clamped { panel.setFrame(clamped, display: true) }
        onFrameChanged?()
    }

    private func isOverGlaze(at screenPoint: NSPoint) -> Bool {
        guard panel.isVisible, drawnPlanter != .terracotta else { return false }
        let point = surface.convert(panel.convertPoint(fromScreen: screenPoint), from: nil)
        return surface.onGlazedPot(at: point)
    }

    func synchronizeHover() {
        // Moving a pot under a stationary pointer is not a new entry.
        let pointer = NSEvent.mouseLocation
        refreshHitTesting(at: pointer)
        lastPointer = pointer
        hoverHitRetries = 0
        hover.reset(overPot: isOverGlaze(at: pointer))
        surface.setGlint(nil)
    }

    func samplePointer(_ pointer: CGPoint) {
        if motionStart != nil {
            renderSpecimen()
            refreshHitTesting(at: pointer)
        }
        let moved = lastPointer != pointer
        if moved || desktopPreferences.interaction == .avoid { refreshHitTesting(at: pointer) }
        avoidance.apply(to: panel)
        if desktopPreferences.interaction == .passThrough || avoidance.faded {
            lastPointer = pointer
            surface.setGlint(nil)
            return
        }
        guard moved || hoverHitRetries > 0 || hover.isPlaying else { return }
        if moved { lastPointer = pointer }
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
        let hit = surface.ink(at: point)
        let ignore = avoidance.update(mode: desktopPreferences.interaction, overInk: hit,
                                      now: ProcessInfo.processInfo.systemUptime) || !hit
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }

    func stopPointerTracking() {
        surface.clearEffect()
        avoidance = PointerAvoidance()
        panel.alphaValue = 1
        lastPointer = nil
        hoverHitRetries = 0
        hover.reset(overPot: false)
        surface.setGlint(nil)
        if motionStart != nil {
            motionStart = nil
            renderSpecimen()
        }
    }
}
