import AppKit
import SwiftUI

/// A transient child window with an explicit screen-space baseline at the foot of the pot.
@MainActor
final class ControlsPanel: NSPanel {
    private let scroll = NSScrollView()
    private weak var plant: PlantSurface?
    private var monitors = [Any]()

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(model: GardenModel) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        setAccessibilityTitle("生长 · 计时与收藏")

        let material = NSVisualEffectView()
        material.material = .popover
        material.state = .active
        material.wantsLayer = true
        material.layer?.cornerRadius = 12
        material.layer?.masksToBounds = true
        contentView = material

        scroll.frame = material.bounds
        scroll.autoresizingMask = [.width, .height]
        scroll.drawsBackground = false
        scroll.scrollerStyle = .overlay
        material.addSubview(scroll)
        let resized: (NSSize) -> Void = { [weak self] in self?.position(contentSize: $0) }
        let view = ControlsView(model: model).background {
            GeometryReader { proxy in
                Color.clear.onChange(of: proxy.size, initial: true) { _, size in resized(size) }
            }
        }
        scroll.documentView = NSHostingView(rootView: view)
    }

    func show(beside plant: PlantSurface) {
        guard let owner = plant.window, let document = scroll.documentView else { return }
        self.plant = plant
        level = owner.level
        position(contentSize: document.fittingSize)
        owner.addChildWindow(self, ordered: .above)
        makeKeyAndOrderFront(nil)

        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let local = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            guard let self else { return event }
            if event.window !== self && event.window !== self.parent { self.dismiss() }
            return event
        }) { monitors.append(local) }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            self?.dismiss()
        }) { monitors.append(global) }
    }

    func reposition() {
        guard isVisible, let size = scroll.documentView?.fittingSize else { return }
        position(contentSize: size)
    }

    private func position(contentSize: NSSize) {
        guard let plant, let owner = plant.window, let document = scroll.documentView,
              contentSize.width > 0, contentSize.height > 0 else { return }
        let pot = owner.convertToScreen(plant.convert(plant.potBounds, to: nil))
        let center = NSPoint(x: pot.midX, y: pot.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? owner.screen
        guard let visible = screen?.visibleFrame else { return }
        let size = NSSize(width: ceil(contentSize.width), height: ceil(contentSize.height))
        let width = min(size.width, visible.width)
        let height = min(size.height, visible.height)
        let x = pot.midX < visible.midX ? pot.maxX + 8 : pot.minX - 8 - width
        let target = NSRect(x: min(max(x, visible.minX), visible.maxX - width),
                            y: min(max(pot.minY, visible.minY), visible.maxY - height),
                            width: width, height: height)
        scroll.hasVerticalScroller = size.height > height
        if document.frame.size != size { document.setFrameSize(size) }
        if frame != target { setFrame(target, display: true) }
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    func dismiss() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        plant = nil
        parent?.removeChildWindow(self)
        orderOut(nil)
    }
}
