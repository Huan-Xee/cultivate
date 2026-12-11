import AppKit
import GrowthCore
import SwiftUI
import UniformTypeIdentifiers

struct CardExportFrame {
    let back: Bool
    let time: Double
    let motion: Double
    let widthScale: Double
    let tilt: KeepsakeTilt
    let duration: TimeInterval

    init(index: Int, reducedMotion: Bool) {
        if reducedMotion {
            back = index == 1
            time = 0
            motion = 0
            widthScale = 1
            tilt = KeepsakeTilt()
            duration = 3
            return
        }
        // Pause on each face. Narrow the print at the turns, without changing the stored card.
        back = index >= 22
        time = Double(index) / 10
        motion = min(1, Double(index) / 18)
        tilt = KeepsakeTilt(translation: CGSize(width: 66 * sin(.pi * motion * 2), height: 0))
        switch index {
        case 20, 23, 34: widthScale = 0.78
        case 21, 22, 35: widthScale = 0.33
        default: widthScale = 1
        }
        switch index {
        case 0: duration = 0.5
        case 19: duration = 0.6
        case 30: duration = 2.2
        default: duration = 0.10
        }
    }
}

struct KeepsakeGIF {
    let keepsake: PlantKeepsake
    let variant: PlantVariant
    let planter: Planter
    let details: CardPersonalization
    let dark: Bool
    let reducedMotion: Bool

    var frameCount: Int { reducedMotion ? 2 : 36 }

    func export(to url: URL, onProgress: @MainActor (Double) -> Void) async throws {
        try await AnimatedGIF.write(to: url, frameCount: frameCount, onProgress: onProgress) { index in
            try autoreleasepool {
                let frame = CardExportFrame(index: index, reducedMotion: reducedMotion)
                let size = PlantKeepsakeCard.size
                let card = PlantKeepsakeCard(keepsake: keepsake, variant: variant, planter: planter,
                                             animationPaused: reducedMotion, details: details, exportFrame: frame)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .frame(width: size.width, height: size.height)
                let renderer = ImageRenderer(content: card)
                renderer.scale = 3
                guard let image = renderer.cgImage else { throw AnimatedGIF.ExportError.render }
                return (image, frame.duration)
            }
        }
    }
}

@MainActor
final class CardExportSession: ObservableObject {
    private weak var window: NSWindow?
    private var savePanel: NSSavePanel?
    private var task: Task<Void, Never>?
    @Published private(set) var progress: Double?
    @Published private(set) var saved = false

    init(window: NSWindow) { self.window = window }

    func save(_ card: KeepsakeGIF) {
        guard let window, savePanel == nil, window.attachedSheet == nil, task == nil else { return }
        let panel = NSSavePanel()
        savePanel = panel
        panel.allowedContentTypes = [.gif]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = card.keepsake.species.name + " · 纪念卡.gif"
        panel.beginSheetModal(for: window) { [weak self, weak panel] response in
            guard let self, let panel, self.savePanel === panel else { return }
            self.savePanel = nil
            guard response == .OK, let url = panel.url else { return }
            self.render(card, to: url)
        }
    }

    private func render(_ card: KeepsakeGIF, to url: URL) {
        saved = false
        progress = 0
        task = Task { [weak self] in
            do {
                try await card.export(to: url) { fraction in
                    if !Task.isCancelled { self?.progress = fraction }
                }
                guard !Task.isCancelled else { return }
                self?.saved = true
            } catch {
                guard !Task.isCancelled, let window = self?.window else { return }
                let alert = NSAlert()
                alert.messageText = "纪念卡导出失败"
                alert.informativeText = error.localizedDescription
                alert.beginSheetModal(for: window, completionHandler: nil)
            }
            self?.progress = nil
            self?.task = nil
        }
    }

    func cancel() {
        savePanel?.cancel(nil)
        savePanel = nil
        task?.cancel()
        task = nil
        progress = nil
    }
}

struct CardExportButton: View {
    @ObservedObject var session: CardExportSession
    let card: () -> KeepsakeGIF

    var body: some View {
        let action = session.progress == nil ? "导出双面高清 GIF" : "取消导出"
        Button {
            if session.progress != nil { session.cancel() }
            else { session.save(card()) }
        } label: {
            ZStack {
                if let progress = session.progress {
                    Circle().trim(from: 0, to: progress).stroke(lineWidth: 1.5)
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "stop.fill").font(.system(size: 8))
                } else {
                    Image(systemName: session.saved ? "checkmark" : "square.and.arrow.up")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .frame(width: 22, height: 22).background(.primary.opacity(0.09), in: Circle())
        }.buttonStyle(.plain).help(action).accessibilityLabel(action)
    }
}
