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
    let gallery: GalleryWindow
    private(set) var boards = [ShelfBoard]()
    private var shelfOrigin: CGPoint?
    private var restoringLoosePots = false
    private var visitorTimer: Timer?
    private var previousVisitor: GardenVisitor?
    private var growthStage: Int?
    private var growthPlanter: Planter?
    private var lastSecrets: Set<GardenSecret> = []
    private var allPots: [DesktopPotWindow] { [primary] + displayed.compactMap { displayWindows[$0.id] } }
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
        gallery = GalleryWindow(model: model)
        keepsakes = PlantKeepsakeWindowController(model: model)
        cabinet = CabinetWindowController(model: model, display: preferences.progressDisplay, showCard: keepsakes.show)
        controls = ControlsPanel(model: model, scaleSettings: preferences.scaleSettings, onShowKeepsake: keepsakes.show,
                                 onOpenCabinet: cabinet.show)
        super.init()
        cabinet.onOpenGallery = { [weak gallery] in gallery?.show() }
        connectGroup(primary)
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
            self.observeGarden(clock)
        }.store(in: &subscriptions)
        preferences.scaleSettings.$percent.dropFirst().sink { [weak self] percent in
            guard let self else { return }
            if self.preferences.progressDisplay.shelf != .none {
                self.arrangeShelf(percent: percent)
                return
            }
            self.primary.resize(to: percent)
            for window in self.displayWindows.values { window.resize(to: percent) }
        }.store(in: &subscriptions)
        preferences.progressDisplay.$lighting.sink { [weak self] lighting in
            self?.setNight(lighting.isNight())
        }.store(in: &subscriptions)
        let display = preferences.progressDisplay
        display.$shelf.dropFirst().sink { [weak self] style in
            guard let self else { return }
            if style == .none {
                self.disbandShelf()
            } else {
                self.arrangeShelf(style: style)
            }
        }.store(in: &subscriptions)
        display.$interaction.dropFirst().sink { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshHitTesting() }
        }.store(in: &subscriptions)
        display.$visitors.dropFirst().sink { [weak self] enabled in
            guard let self else { return }
            self.visitorTimer?.invalidate()
            if enabled { self.scheduleVisit(first: true) }
            else {
                for pot in self.allPots { if case .visitor = pot.surface.playing { pot.surface.clearEffect() } }
            }
        }.store(in: &subscriptions)
        display.$effects.dropFirst().sink { [weak self] enabled in
            guard let self else { return }
            if enabled {
                Task { @MainActor [weak self] in self?.refreshSecrets() }
            } else {
                self.lastSecrets = []
                self.growthStage = nil
                for pot in self.allPots {
                    if case .visitor = pot.surface.playing { continue }
                    pot.surface.clearEffect()
                }
            }
        }.store(in: &subscriptions)
        if preferences.visible { show() }
    }

    private func syncDisplays(_ items: [DisplaySpecimen]) {
        let previous = Dictionary(uniqueKeysWithValues: displayed.map { ($0.id, $0) })
        displayed = items
        let ids = Set(items.map(\.id))
        for id in displayWindows.keys where !ids.contains(id) {
            let old = displayWindows.removeValue(forKey: id)
            old?.stopPointerTracking()
            old?.panel.orderOut(nil)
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
            connectGroup(window)
            window.onPositionSaved = { [weak model] point in model?.moveDisplay(item.id, to: point) }
            window.surface.openControls = { [weak self] in self?.openDisplayMenu(item.id) }
            displayWindows[item.id] = window
            if preferences.visible { window.panel.orderFrontRegardless(); window.synchronizeHover() }
            if item.origin == nil {
                let freePosition = window.panel.frame.origin
                // The clock publishes its next value before committing it. Persist the initial position afterwards.
                Task { @MainActor [weak self, weak window] in
                    guard let self, let window, self.displayWindows[item.id] === window,
                          self.model.garden.displays.contains(where: { $0.id == item.id && $0.origin == nil }) else { return }
                    self.model.moveDisplay(item.id, to: freePosition)
                }
            }
        }
        if !restoringLoosePots && preferences.progressDisplay.shelf != .none { arrangeShelf() }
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
        for board in boards { board.panel.level = panel.level }
        for window in displayWindows.values { window.panel.level = panel.level }
    }

    func restorePosition() {
        if preferences.progressDisplay.shelf != .none { arrangeShelf(); return }
        restoreLoosePots()
    }

    private func restoreLoosePots() {
        restoringLoosePots = true
        defer { restoringLoosePots = false }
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
        let display = preferences.progressDisplay
        display.$shelf.dropFirst().sink { [weak self] style in
            guard let self else { return }
            if style == .none {
                self.disbandShelf()
            } else {
                self.arrangeShelf(style: style)
            }
        }.store(in: &subscriptions)
        display.$interaction.dropFirst().sink { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshHitTesting() }
        }.store(in: &subscriptions)
        display.$visitors.dropFirst().sink { [weak self] enabled in
            guard let self else { return }
            self.visitorTimer?.invalidate()
            if enabled { self.scheduleVisit(first: true) }
            else {
                for pot in self.allPots { if case .visitor = pot.surface.playing { pot.surface.clearEffect() } }
            }
        }.store(in: &subscriptions)
        display.$effects.dropFirst().sink { [weak self] enabled in
            guard let self else { return }
            if enabled {
                Task { @MainActor [weak self] in self?.refreshSecrets() }
            } else {
                self.lastSecrets = []
                self.growthStage = nil
                for pot in self.allPots {
                    if case .visitor = pot.surface.playing { continue }
                    pot.surface.clearEffect()
                }
            }
        }.store(in: &subscriptions)
        if preferences.visible { show() } else {
            controls.dismiss()
            panel.orderOut(nil)
            for board in boards { board.panel.orderOut(nil) }
            for window in displayWindows.values { window.panel.orderOut(nil) }
            stopPointerTracking()
        }
    }

    private func show() {
        for board in boards { board.panel.orderFrontRegardless() }
        for window in displayWindows.values { window.panel.orderFrontRegardless() }
        panel.orderFrontRegardless()
        resumePointerTracking()
    }

    func resumePointerTracking() {
        guard panel.isVisible, pointerTimer == nil else { return }
        if preferences.progressDisplay.visitors { scheduleVisit(first: true) }
        refreshSecrets()
        observeGarden(model.clock)
        primary.synchronizeHover()
        for window in displayWindows.values { window.synchronizeHover() }
        // Ignored transparent panels miss mouse-moved events. Sample the cursor once for the entire collection.
        let timer = Timer(timeInterval: 1.0 / 40, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let cursor = NSEvent.mouseLocation
                let settings = self.preferences.progressDisplay
                for board in self.boards { board.sample(cursor, interaction: settings.interaction, locked: settings.locked) }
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
        visitorTimer?.invalidate()
        visitorTimer = nil
        growthStage = nil
        lastSecrets = []
        pointerTimer?.invalidate()
        pointerTimer = nil
        lightingTimer?.invalidate()
        lightingTimer = nil
        primary.stopPointerTracking()
        for window in displayWindows.values { window.stopPointerTracking() }
    }

    func shutdown() {
        subscriptions.removeAll()
        if panel.isVisible && preferences.progressDisplay.shelf == .none { preferences.origin = panel.frame.origin }
        for board in boards { board.close() }
        boards.removeAll()
        gallery.close()
        stopPointerTracking()
        controls.dismiss()
        keepsakes.window?.close()
        cabinet.close()
        for window in displayWindows.values { window.panel.orderOut(nil) }
        panel.orderOut(nil)
    }
}

// A shelf owns only its strips. The pots keep their original panels and pixel-accurate hit tests.
extension PlantPanel {
    private func connectGroup(_ pot: DesktopPotWindow) {
        pot.dragGroup = { [weak self, weak pot] cursor, grab in
            guard let self, let pot, let origin = self.shelfOrigin else { return }
            let frame = pot.panel.frame
            let next = CGPoint(x: origin.x + cursor.x - frame.minX - grab.x * frame.width,
                               y: origin.y + cursor.y - frame.minY - grab.y * frame.height)
            self.arrangeShelf(movingTo: next, cursor: cursor)
        }
        pot.groupDragEnded = { [weak self] in self?.saveGroupPosition() }
        pot.onSecretTap = { [weak self, weak pot] in
            guard let self, let pot, let secret = pot.secret, self.preferences.progressDisplay.effects else { return }
            self.play(secret, on: pot)
        }
    }

    private func saveGroupPosition() {
        preferences.progressDisplay.shelfOrigin = shelfOrigin
    }

    private func disbandShelf() {
        for board in boards { board.close() }
        boards.removeAll()
        shelfOrigin = nil
        restoreLoosePots()
    }

    private func arrangeShelf(style: ShelfStyle? = nil, percent: Int? = nil, movingTo proposed: CGPoint? = nil,
                              cursor: CGPoint? = nil) {
        let settings = preferences.progressDisplay
        let appearance = style ?? settings.shelf
        guard appearance != .none, let main = NSScreen.main else { return }
        let windows = allPots
        let screens = NSScreen.screens
        let origin = proposed ?? shelfOrigin ?? settings.shelfOrigin ?? preferences.origin ?? panel.frame.origin
        let index = PlantWindowPlacement.screenIndex(for: CGRect(origin: origin, size: panel.frame.size),
                                                       pointer: cursor, screens: screens.map(\.frame))
        let desktop = (index.map { screens[$0] } ?? main).visibleFrame
        let layout = ShelfLayout(count: windows.count, percent: percent ?? preferences.scaleSettings.percent,
                                 origin: origin, desktop: desktop)
        shelfOrigin = layout.frame.origin
        while boards.count > layout.boards.count { boards.removeLast().close() }
        while boards.count < layout.boards.count {
            let board = ShelfBoard()
            board.panel.level = panel.level
            board.onDrag = { [weak self] cursor, next in
                guard let self, !self.preferences.progressDisplay.locked else { return }
                self.arrangeShelf(movingTo: next, cursor: cursor)
            }
            board.onEnd = { [weak self] in self?.saveGroupPosition() }
            boards.append(board)
        }
        for (board, frame) in zip(boards, layout.boards) {
            board.update(frame: frame, style: appearance, count: Int((frame.width / layout.pots[0].width).rounded()),
                         origin: layout.frame.origin)
            if preferences.visible && !board.panel.isVisible {
                if panel.isVisible { board.panel.order(.below, relativeTo: panel.windowNumber) }
                else { board.panel.orderFrontRegardless() }
            }
        }
        for (pot, frame) in zip(windows, layout.pots) { pot.positionInGroup(frame) }
        if proposed == nil { saveGroupPosition() }
        controls.reposition()
    }
}

extension PlantPanel {
    private func scheduleVisit(first: Bool) {
        visitorTimer?.invalidate()
        guard panel.isVisible else { return }
        let delay = first ? Double.random(in: 45...90) : Double.random(in: 240...540)
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.preferences.progressDisplay.visitors else { return }
                self.inviteVisitor()
                self.scheduleVisit(first: false)
            }
        }
        timer.tolerance = 3
        RunLoop.main.add(timer, forMode: .common)
        visitorTimer = timer
    }

    func inviteVisitor() {
        guard panel.isVisible, preferences.progressDisplay.visitors,
              let pot = allPots.filter({ $0.panel.isVisible && $0.surface.playing == nil }).randomElement() else { return }
        let guests: [GardenVisitor] = [.butterfly,.butterfly,.butterfly,.bee,.bee,.bee,.ladybug,.ladybug,.bird,.bird,.cat]
        guard let visitor = guests.filter({ $0 != previousVisitor }).randomElement() else { return }
        previousVisitor = visitor
        pot.surface.play(.visitor(visitor), progress: pot.progress)
        model.meet(visitor)
    }

    private func observeGarden(_ clock: GardenClock) {
        guard panel.isVisible, preferences.progressDisplay.effects else { return }
        let garden = clock.garden
        let stage = Int(garden.progress(of: garden.selected) * 10)
        if clock.running && stage < 10 && garden.planter != .terracotta {
            if (growthStage != stage || growthPlanter != garden.planter), surface.playing == nil {
                surface.play(.planter(garden.planter), progress: primary.progress)
            }
            growthStage = stage
            growthPlanter = garden.planter
        } else { growthStage = nil }

        // Published clocks arrive before their stored value changes. Defer writes to avoid re-entrancy.
        let current = garden.activeSecrets
        guard current != lastSecrets || current.contains(where: { garden.date(for: $0) == nil }) else { return }
        let upcoming = current.subtracting(lastSecrets).union(current.filter { garden.date(for: $0) == nil })
        lastSecrets = current
        guard !upcoming.isEmpty else { return }
        Task { @MainActor [weak self] in self?.refreshSecrets(only: upcoming) }
    }

    private func refreshSecrets(only requested: Set<GardenSecret>? = nil) {
        guard panel.isVisible, preferences.progressDisplay.effects else { return }
        let matches = model.garden.activeSecrets
        lastSecrets = matches
        for pot in allPots {
            guard let secret = pot.secret, (requested ?? matches).contains(secret), matches.contains(secret) else { continue }
            play(secret, on: pot)
        }
    }

    private func play(_ secret: GardenSecret, on pot: DesktopPotWindow) {
        guard pot.panel.isVisible else { return }
        pot.surface.play(.secret(secret), progress: 1)
        model.discover(secret)
    }
}
