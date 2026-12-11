import AppKit
import Combine
import GrowthCore

@MainActor
final class PlantPanel: NSObject {
    private let model: GardenModel
    private let preferences: DesktopPreferences
    private let primary: DesktopPotWindow
    var panel: NSPanel { primary.panel }
    var surface: PlantSurface { primary.surface }
    let controls: ControlsPanel
    let keepsakes: PlantKeepsakeWindowController
    let cabinet: CabinetWindowController
    private(set) var displayWindows = [UUID: DesktopPotWindow]()
    private var displayed = [DisplaySpecimen]()
    private var subscriptions = Set<AnyCancellable>()
    private var pointerTimer: Timer?
    private var lightingTimer: Timer?
    private var night: Bool

    init(model: GardenModel, preferences: DesktopPreferences) {
        self.model = model
        self.preferences = preferences
        let garden = model.garden
        let species = garden.selected
        night = preferences.progressDisplay.lighting.isNight()
        primary = DesktopPotWindow(species: species, variant: garden.variant(for: species),
                                   planter: garden.planter, progress: garden.progress(of: species),
                                   preferences: preferences, night: night, isPrimary: true)
        keepsakes = PlantKeepsakeWindowController(model: model)
        cabinet = CabinetWindowController(model: model, display: preferences.progressDisplay, showCard: keepsakes.show)
        controls = ControlsPanel(model: model, scaleSettings: preferences.scaleSettings, onShowKeepsake: keepsakes.show,
                                 onOpenCabinet: cabinet.show)
        super.init()
        primary.onFrameChanged = { [weak controls] in controls?.reposition() }
        primary.onPositionSaved = { [weak preferences] point in preferences?.origin = point }
        surface.openControls = { [weak self] in self?.toggleControls() }
        cabinet.onPlace = { [weak self] in
            guard let self, !self.preferences.visible else { return }
            self.toggleVisibility()
        }
        restorePosition()
        applyLevel()
        model.$clock.sink { [weak self] clock in
            guard let self else { return }
            self.primary.updateDrawing(clock)
            if self.displayed != clock.garden.displays { self.syncDisplays(clock.garden.displays) }
        }.store(in: &subscriptions)
        preferences.scaleSettings.$percent.dropFirst().sink { [weak self] percent in
            guard let self else { return }
            self.primary.resize(to: percent)
            for window in self.displayWindows.values { window.resize(to: percent) }
        }.store(in: &subscriptions)
        preferences.progressDisplay.$lighting.sink { [weak self] lighting in
            self?.setNight(lighting.isNight())
        }.store(in: &subscriptions)
        if preferences.visible { show() }
    }

    private func syncDisplays(_ items: [DisplaySpecimen]) {
        let previous = Dictionary(uniqueKeysWithValues: displayed.map { ($0.id, $0) })
        displayed = items
        let ids = Set(items.map(\.id))
        for id in displayWindows.keys where !ids.contains(id) {
            displayWindows.removeValue(forKey: id)?.panel.orderOut(nil)
        }
        for item in items where previous[item.id] != item {
            let old = previous[item.id]
            if let existing = displayWindows[item.id], old?.species == item.species,
               old?.variant == item.variant, old?.planter == item.planter {
                if existing.panel.frame.origin != item.origin { existing.restorePosition(item.origin) }
                continue
            }
            displayWindows[item.id]?.panel.orderOut(nil)
            let window = DesktopPotWindow(species: item.species, variant: item.variant, planter: item.planter,
                                          progress: 1, preferences: preferences, night: night, isPrimary: false)
            window.restorePosition(item.origin, avoiding: [panel.frame] + displayWindows.values.map { $0.panel.frame })
            window.onPositionSaved = { [weak model] point in model?.moveDisplay(item.id, to: point) }
            window.surface.openControls = { [weak self] in self?.openDisplayMenu(item.id) }
            displayWindows[item.id] = window
            if preferences.visible { window.panel.orderFrontRegardless(); window.synchronizeHover() }
            if item.origin == nil {
                // The clock publishes its next value before committing it. Persist the initial position afterwards.
                Task { @MainActor [weak self, weak window] in
                    guard let self, let window, self.displayWindows[item.id] === window,
                          self.model.garden.displays.contains(where: { $0.id == item.id && $0.origin == nil }) else { return }
                    self.model.moveDisplay(item.id, to: window.panel.frame.origin)
                }
            }
        }
    }

    private func openDisplayMenu(_ id: UUID) {
        guard let item = displayed.first(where: { $0.id == id }), let window = displayWindows[id] else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(withTitle: item.species.name + " · " + item.variant.name(for: item.species), action: nil,
                     keyEquivalent: "").isEnabled = false
        let canSwitch = model.garden.active == nil
        let switchItem = menu.addItem(withTitle: canSwitch ? "设为计时盆" : "结束本次计时后可切换",
                                      action: #selector(promote(_:)), keyEquivalent: "")
        switchItem.isEnabled = canSwitch
        let removeItem = menu.addItem(withTitle: "收起这盆", action: #selector(remove(_:)), keyEquivalent: "")
        for action in [switchItem, removeItem] {
            action.target = self
            action.representedObject = id
        }
        menu.popUp(positioning: nil, at: CGPoint(x: window.surface.potBounds.midX, y: window.surface.potBounds.maxY),
                   in: window.surface)
    }

    @objc private func promote(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { model.promoteDisplay(id) }
    }
    @objc private func remove(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { model.removeDisplay(id) }
    }

    private func setNight(_ value: Bool) {
        guard value != night else { return }
        night = value
        primary.setNight(value)
        for window in displayWindows.values { window.setNight(value) }
    }

    func applyLevel() {
        panel.level = preferences.pinned ? .floating : .normal
        controls.level = panel.level
        for window in displayWindows.values { window.panel.level = panel.level }
    }

    func restorePosition() {
        primary.restorePosition(preferences.origin)
        preferences.origin = panel.frame.origin
        var occupied = [panel.frame]
        for item in displayed {
            guard let window = displayWindows[item.id] else { continue }
            window.restorePosition(item.origin, avoiding: occupied)
            occupied.append(window.panel.frame)
            if window.panel.frame.origin != item.origin { model.moveDisplay(item.id, to: window.panel.frame.origin) }
        }
    }

    func toggleControls() {
        if controls.isVisible { controls.dismiss() }
        else { controls.show(beside: surface) }
    }

    func toggleVisibility() {
        preferences.visible.toggle()
        if preferences.visible { show() } else {
            controls.dismiss()
            panel.orderOut(nil)
            for window in displayWindows.values { window.panel.orderOut(nil) }
            stopPointerTracking()
        }
    }

    private func show() {
        for window in displayWindows.values { window.panel.orderFrontRegardless() }
        panel.orderFrontRegardless()
        resumePointerTracking()
    }

    func resumePointerTracking() {
        guard panel.isVisible, pointerTimer == nil else { return }
        primary.synchronizeHover()
        for window in displayWindows.values { window.synchronizeHover() }
        // Ignored transparent panels miss mouse-moved events. Sample the cursor once for the entire collection.
        let timer = Timer(timeInterval: 1.0 / 40, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let cursor = NSEvent.mouseLocation
                self.primary.samplePointer(cursor)
                for window in self.displayWindows.values { window.samplePointer(cursor) }
            }
        }
        timer.tolerance = 0.004
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
        setNight(preferences.progressDisplay.lighting.isNight())
        let nextMinute = Date(timeIntervalSince1970: (floor(Date().timeIntervalSince1970 / 60) + 1) * 60)
        let lighting = Timer(fire: nextMinute, interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.setNight(self.preferences.progressDisplay.lighting.isNight())
            }
        }
        RunLoop.main.add(lighting, forMode: .common)
        lightingTimer = lighting
    }

    func refreshHitTesting(at point: CGPoint = NSEvent.mouseLocation) {
        primary.refreshHitTesting(at: point)
        for window in displayWindows.values { window.refreshHitTesting(at: point) }
    }

    func stopPointerTracking() {
        pointerTimer?.invalidate()
        pointerTimer = nil
        lightingTimer?.invalidate()
        lightingTimer = nil
        primary.stopPointerTracking()
        for window in displayWindows.values { window.stopPointerTracking() }
    }

    func shutdown() {
        subscriptions.removeAll()
        if panel.isVisible { preferences.origin = panel.frame.origin }
        stopPointerTracking()
        controls.dismiss()
        keepsakes.window?.close()
        cabinet.close()
        for window in displayWindows.values { window.panel.orderOut(nil) }
        panel.orderOut(nil)
    }
}
