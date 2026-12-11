import AppKit
import Combine
import GrowthCore

@MainActor
public final class GrowthDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var model: GardenModel!
    private let notifications = GardenNotifications()
    private let updates = AppUpdates()
    private let preferences = DesktopPreferences()
    private var plant: PlantPanel!
    private var status: NSStatusItem!
    private let menu = NSMenu()
    private var settingsWindow: AppSettingsWindow?
    private var report: FocusReportWindow!
    private var shelfItems = [ShelfStyle: NSMenuItem]()
    private var modeItems = [DesktopInteraction: NSMenuItem]()
    private var lockAction: NSMenuItem!
    private var focusCalendar: FocusCalendarWindowController?
    private var updateAction: NSMenuItem!
    private var updateIndicator: AnyCancellable?
    private var heading: NSMenuItem!
    private var totalFocus: NSMenuItem!
    private var storageError: NSMenuItem!
    private var timerAction: NSMenuItem!
    private var endAction: NSMenuItem!
    private var showAction: NSMenuItem!
    private var pinAction: NSMenuItem!
    private var planterItems = [Planter: NSMenuItem]()
    private var plantItems = [Species: NSMenuItem]()
    private var keepsakeItems = [Species: NSMenuItem]()
    private var keepsakeEntry: NSMenuItem!
    private var replantAction: NSMenuItem!
    #if DEBUG
    private var speedAction: NSMenuItem!
    #endif

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        #if DEBUG
        let folder = "Growth-Debug"
        #else
        let folder = "Growth"
        #endif
        model = GardenModel(file: GardenFile(url: support.appendingPathComponent(folder).appendingPathComponent("garden.json")))
        notifications.growthCount = { [weak model] species in model?.garden.growthCount(for: species) ?? 0 }
        model.onTimerStarted = { [weak notifications] in notifications?.requestPermissionIfNeeded() }
        model.onMilestones = { [weak notifications, weak model] in
            notifications?.receive($0, newMutations: model?.newMutations ?? [])
        }
        report = FocusReportWindow(model: model)
        plant = PlantPanel(model: model, preferences: preferences)
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateIndicator = updates.$availableVersion.sink { [weak self] version in
            guard let button = self?.status.button else { return }
            let label = version.map { "生长 · v" + $0 + " 可更新" } ?? "生长"
            button.image = NSImage(systemSymbolName: version == nil ? "leaf.fill" : "arrow.down.circle.fill",
                                   accessibilityDescription: label)
            button.toolTip = label
            button.setAccessibilityLabel(label)
        }
        buildMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        status.menu = menu

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        updates.start()
    }

    private func buildMenu() {
        heading = add("", to: menu, action: nil)
        totalFocus = add("", to: menu, action: nil)
        storageError = add("", to: menu, action: nil)
        timerAction = add("", to: menu, action: #selector(primary))
        endAction = add("结束计时", to: menu, action: #selector(finish))
        menu.addItem(.separator())
        add("打开收藏柜…", to: menu, action: #selector(openCabinet))
        add("奇遇图鉴…", to: menu, action: #selector(openGallery))
        add("专注日历…", to: menu, action: #selector(openCalendar))
        add("专注报告…", to: menu, action: #selector(openReport))
        let collection = add("我的植物", to: menu, action: nil)
        collection.isEnabled = true
        let choices = NSMenu()
        choices.autoenablesItems = false
        choices.delegate = self
        collection.submenu = choices
        for species in Species.allCases {
            let item = add(species.name, to: choices, action: #selector(selectPlant(_:)))
            item.representedObject = species.rawValue
            plantItems[species] = item
        }
        choices.addItem(.separator())
        replantAction = add("再种一盆", to: choices, action: #selector(replant))
        keepsakeEntry = add("纪念卡", to: choices, action: nil)
        let keepsakeMenu = NSMenu()
        keepsakeMenu.autoenablesItems = false
        keepsakeMenu.delegate = self
        keepsakeEntry.submenu = keepsakeMenu
        for species in Species.allCases {
            let item = add(species.name, to: keepsakeMenu, action: #selector(showKeepsake(_:)))
            item.representedObject = species.rawValue
            keepsakeItems[species] = item
        }
        let pots = NSMenu()
        pots.autoenablesItems = false
        pots.delegate = self
        let shelf = add("我的花盆", to: menu, action: nil)
        shelf.submenu = pots
        shelf.isEnabled = true
        for pot in Planter.allCases {
            let item = add(pot.name, to: pots, action: #selector(selectPlanter(_:)))
            item.representedObject = pot.rawValue
            planterItems[pot] = item
        }
        let desktop = add("桌面布置", to: menu, action: nil)
        let layout = NSMenu()
        layout.autoenablesItems = false
        layout.delegate = self
        desktop.submenu = layout
        desktop.isEnabled = true
        for style in ShelfStyle.allCases {
            let item = add(style.title, to: layout, action: #selector(setShelf(_:)))
            item.representedObject = style.rawValue
            shelfItems[style] = item
        }
        layout.addItem(.separator())
        lockAction = add("锁定位置", to: layout, action: #selector(lockPosition))
        for mode in DesktopInteraction.allCases {
            let item = add(mode.title, to: layout, action: #selector(setMode(_:)))
            item.representedObject = mode.rawValue
            modeItems[mode] = item
        }
        showAction = add("", to: menu, action: #selector(visibility))
        pinAction = add("窗口置顶", to: menu, action: #selector(pin))
        #if DEBUG
        menu.addItem(.separator())
        speedAction = add("加速生长 ×\(Int(GrowthConfig.acceleratedRate))", to: menu, action: #selector(accelerate))
        #endif
        menu.addItem(.separator())
        add("设置…", to: menu, action: #selector(showSettings)).keyEquivalent = ","
        updateAction = add("检查更新…", to: menu, action: #selector(checkForUpdates))
        add("退出生长", to: menu, action: #selector(quit)).keyEquivalent = "q"
        menuNeedsUpdate(menu)
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        let garden = model.garden
        updateAction.title = updates.availableVersion.map { "更新到 v" + $0 + "…" } ?? "检查更新…"
        updateAction.isEnabled = updates.isAvailable && !updates.isChecking
        keepsakeEntry.isEnabled = !garden.collection.isEmpty
        replantAction.title = (garden.selected.isDiorama ? "再养一景 · " : "再种一盆") + garden.selected.name
        replantAction.isHidden = garden.progress(of: garden.selected) < 1
        replantAction.isEnabled = garden.canReplant(garden.selected)
        for (species, item) in keepsakeItems { item.isHidden = !garden.collection.contains(species) }
        heading.title = "生长 · " + garden.selected.name
        totalFocus.title = "累计专注 " + clockText(model.clock.focusSeconds)
        storageError.title = model.storageMessage ?? ""
        storageError.isHidden = model.storageMessage == nil
        let suffix = garden.active.map { "  " + clockText($0.elapsed) } ?? ""
        timerAction.title = model.primaryTitle + "计时" + suffix
        endAction.isEnabled = garden.active != nil
        for (species, item) in plantItems {
            let available = garden.unlocked.contains(species)
            item.title = species.name + (garden.collection.contains(species) ? " · 已收藏" : (available ? "" : " · 未解锁"))
            item.isEnabled = available && garden.active == nil
            item.state = species == garden.selected ? .on : .off
        }
        for (pot, item) in planterItems {
            let available = model.clock.canUse(pot)
            item.title = pot.name + (available ? "" : " · 累计 \(pot.unlockMinutes) 分钟")
            item.isEnabled = available
            item.state = pot == garden.planter ? .on : .off
        }
        let display = preferences.progressDisplay
        for (style, item) in shelfItems { item.state = display.shelf == style ? .on : .off }
        for (mode, item) in modeItems { item.state = display.interaction == mode ? .on : .off }
        lockAction.state = display.locked ? .on : .off
        showAction.title = preferences.visible ? "隐藏植物" : "显示植物"
        pinAction.state = preferences.pinned ? .on : .off
        #if DEBUG
        speedAction.state = model.clock.accelerated ? .on : .off
        #endif
    }

    @discardableResult
    private func add(_ title: String, to parent: NSMenu, action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = action != nil
        parent.addItem(item)
        return item
    }

    @objc private func primary() { model.primary() }
    @objc private func replant() { model.replant() }
    @objc private func finish() { model.finish() }
    @objc private func selectPlant(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String, let species = Species(rawValue: id) { model.select(species) }
    }
    @objc private func selectPlanter(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String, let pot = Planter(rawValue: id) { model.selectPlanter(pot) }
    }
    @objc private func showKeepsake(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, let species = Species(rawValue: id) else { return }
        plant.controls.dismiss()
        plant.keepsakes.show(species)
    }
    @objc private func visibility() { plant.toggleVisibility() }
    @objc private func openCabinet() { plant.controls.dismiss(); plant.cabinet.show() }
    @objc private func openGallery() { plant.controls.dismiss(); plant.gallery.show() }
    @objc private func openReport() { plant.controls.dismiss(); report.show() }
    @objc private func lockPosition() { preferences.progressDisplay.locked.toggle() }
    @objc private func setShelf(_ item: NSMenuItem) {
        if let id = item.representedObject as? String, let style = ShelfStyle(rawValue: id) {
            preferences.progressDisplay.shelf = style
        }
    }
    @objc private func setMode(_ item: NSMenuItem) {
        if let id = item.representedObject as? String, let mode = DesktopInteraction(rawValue: id) {
            preferences.progressDisplay.interaction = mode
        }
    }
    @objc private func openCalendar() {
        plant.controls.dismiss()
        if focusCalendar == nil { focusCalendar = FocusCalendarWindowController(model: model, report: report) }
        focusCalendar?.show()
    }
    @objc private func showSettings() {
        if settingsWindow == nil {
            settingsWindow = AppSettingsWindow(notifications: notifications, display: preferences.progressDisplay,
                                               updates: updates, model: model)
        }
        notifications.refreshPermission()
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    @objc private func pin() { preferences.pinned.toggle(); plant.applyLevel() }
    @objc private func checkForUpdates() { updates.checkManually() }
    #if DEBUG
    @objc private func accelerate() { model.accelerate() }
    #endif
    @objc private func willSleep() { plant.stopPointerTracking(); model.sleep() }
    @objc private func didWake() { model.wake(); plant.resumePointerTracking() }
    @objc private func displaysChanged() { plant.restorePosition(); plant.refreshHitTesting() }
    @objc private func quit() { NSApp.terminate(nil) }

    public func applicationWillTerminate(_ notification: Notification) {
        focusCalendar?.close()
        report.close()
        model.shutdown()
        plant.shutdown()
    }
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
