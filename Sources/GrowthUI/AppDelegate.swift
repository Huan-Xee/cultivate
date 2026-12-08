import AppKit
import GrowthCore

@MainActor
public final class GrowthDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var model: GardenModel!
    private let preferences = DesktopPreferences()
    private var plant: PlantPanel!
    private var status: NSStatusItem!
    private let menu = NSMenu()
    private var heading: NSMenuItem!
    private var storageError: NSMenuItem!
    private var timerAction: NSMenuItem!
    private var endAction: NSMenuItem!
    private var showAction: NSMenuItem!
    private var pinAction: NSMenuItem!
    private var planterItems = [Planter: NSMenuItem]()
    private var plantItems = [Species: NSMenuItem]()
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
        plant = PlantPanel(model: model, preferences: preferences)
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: "生长")
        status.button?.toolTip = "生长"
        status.button?.setAccessibilityLabel("生长")
        buildMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        status.menu = menu

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    private func buildMenu() {
        heading = add("", to: menu, action: nil)
        storageError = add("", to: menu, action: nil)
        timerAction = add("", to: menu, action: #selector(primary))
        endAction = add("结束计时", to: menu, action: #selector(finish))
        menu.addItem(.separator())
        let collection = add("我的植物", to: menu, action: nil)
        collection.isEnabled = true
        let choices = NSMenu()
        choices.autoenablesItems = false
        collection.submenu = choices
        for species in Species.allCases {
            let item = add(species.name, to: choices, action: #selector(selectPlant(_:)))
            item.representedObject = species.rawValue
            plantItems[species] = item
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
        showAction = add("", to: menu, action: #selector(visibility))
        pinAction = add("窗口置顶", to: menu, action: #selector(pin))
        #if DEBUG
        menu.addItem(.separator())
        speedAction = add("加速生长 ×\(Int(GrowthConfig.acceleratedRate))", to: menu, action: #selector(accelerate))
        #endif
        menu.addItem(.separator())
        add("退出生长", to: menu, action: #selector(quit)).keyEquivalent = "q"
        menuNeedsUpdate(menu)
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        let garden = model.garden
        heading.title = "生长 · " + garden.selected.name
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
    @objc private func finish() { model.finish() }
    @objc private func selectPlant(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String, let species = Species(rawValue: id) { model.select(species) }
    }
    @objc private func selectPlanter(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String, let pot = Planter(rawValue: id) { model.selectPlanter(pot) }
    }
    @objc private func visibility() { plant.toggleVisibility() }
    @objc private func pin() { preferences.pinned.toggle(); plant.applyLevel() }
    #if DEBUG
    @objc private func accelerate() { model.accelerate() }
    #endif
    @objc private func willSleep() { model.sleep() }
    @objc private func didWake() { model.wake(); plant.refreshHitTesting() }
    @objc private func displaysChanged() { plant.restorePosition(); plant.refreshHitTesting() }
    @objc private func quit() { NSApp.terminate(nil) }

    public func applicationWillTerminate(_ notification: Notification) {
        model.shutdown()
        plant.shutdown()
    }
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
