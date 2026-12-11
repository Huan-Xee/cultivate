import AppKit
import Combine
import GrowthCore
import SwiftUI

@MainActor
final class PlantKeepsakeWindowController: NSObject, NSWindowDelegate {
    private let model: GardenModel
    private(set) var window: NSWindow?
    private var exporter: CardExportSession?
    private var observation: AnyCancellable?

    init(model: GardenModel) { self.model = model }

    func show(_ species: Species) {
        show(species, variant: nil, planter: nil)
    }

    func show(_ species: Species, variant: PlantVariant?, planter: Planter?) {
        guard let card = model.garden.keepsake(for: species) else { return }
        let window = self.window ?? makeWindow()
        guard window.attachedSheet == nil else { window.makeKeyAndOrderFront(nil); return }
        exporter?.cancel()
        let session = CardExportSession(window: window)
        exporter = session
        let close: () -> Void = { [weak window] in window?.close() }
        let customize: (CardPersonalization) -> Void = { [weak model] details in
            model?.customizeCard(species, details: details)
        }
        let host = NSHostingView(rootView: PlantKeepsakeCard(keepsake: card,
                                                            variant: variant ?? model.garden.variant(for: species),
                                                            planter: planter ?? model.garden.planter,
                                                            details: model.garden.cardDetails?[species] ?? CardPersonalization(),
                                                            onCustomize: customize, exporter: session, onClose: close))
        host.sizingOptions = []
        window.contentView = host
        (window as? KeepsakeWindow)?.keepOnDesktop()
        observation = model.$clock.map { clock in
            let selected = variant.flatMap { clock.garden.canUse($0, for: species) ? $0 : nil }
            let pot = planter.flatMap { clock.canUse($0) ? $0 : nil }
            return (clock.garden.keepsake(for: species), selected ?? clock.garden.variant(for: species),
                    pot ?? clock.garden.planter, clock.garden.cardDetails?[species] ?? CardPersonalization())
        }.removeDuplicates(by: ==).dropFirst()
            .sink { [weak host] record, variant, pot, details in
                guard let record else { close(); return }
                guard let host else { return }
                host.rootView = PlantKeepsakeCard(keepsake: record, variant: variant, planter: pot,
                                                  animationPaused: host.rootView.animationPaused, details: details,
                                                  onCustomize: customize, exporter: session, onClose: close)
            }
        window.title = species.name + " · 纪念卡"
        window.setAccessibilityTitle(window.title)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let panel = KeepsakeWindow(contentRect: NSRect(origin: .zero, size: PlantKeepsakeCard.size),
                                   styleMask: [.borderless, .closable], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.center()
        NotificationCenter.default.addObserver(self, selector: #selector(desktopChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        self.window = panel
        return panel
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window, let host = window.contentView as? NSHostingView<PlantKeepsakeCard> else { return }
        host.rootView.animationPaused = !window.occlusionState.contains(.visible)
    }

    func windowWillClose(_ notification: Notification) {
        exporter?.cancel()
        exporter = nil
        observation = nil
        window?.contentView = nil
    }

    @objc private func desktopChanged() { (window as? KeepsakeWindow)?.keepOnDesktop() }
}

final class KeepsakeWindow: NSPanel {
    func keepOnDesktop(pointer: CGPoint? = nil, grab: CGPoint? = nil) {
        let screens = NSScreen.screens
        let index = PlantWindowPlacement.screenIndex(for: frame, pointer: pointer, screens: screens.map(\.frame))
        guard let desktop = (index.map { screens[$0] } ?? NSScreen.main)?.visibleFrame else { return }
        let fitted = PlantWindowPlacement.fittedSize(PlantKeepsakeCard.size, in: desktop)
        let origin: CGPoint
        if let pointer, let grab {
            origin = CGPoint(x: pointer.x - grab.x * fitted.width, y: pointer.y - grab.y * fitted.height)
        } else {
            origin = CGPoint(x: frame.midX - fitted.width / 2, y: frame.midY - fitted.height / 2)
        }
        let target = PlantWindowPlacement.clamped(CGRect(origin: origin, size: fitted), to: desktop)
        if frame != target { setFrame(target, display: true) }
    }
    override var canBecomeKey: Bool { true }
    override func performClose(_ sender: Any?) { close() }
    override func cancelOperation(_ sender: Any?) { close() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           let editor = firstResponder as? NSTextView, editor.isEditable {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "a": editor.selectAll(self)
            case "c": editor.copy(self)
            case "x": editor.cut(self)
            case "v": editor.paste(self)
            case "z": editor.undoManager?.undo()
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
