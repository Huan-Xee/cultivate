import AppKit
import GrowthCore
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// The replay is an independent rendering of one specimen, even if the timer keeps running.
struct GrowthReplay: Equatable {
    let species: Species
    let variant: PlantVariant
    let planter: Planter
    var night = false

    static let duration = 6.0
    static let frameCount = 61

    func drawing(at fraction: Double) -> BotanicalDrawing {
        BotanicalDrawing(species, progress: fraction, planter: planter, variant: variant, night: night)
    }

    @MainActor
    private func frame(at fraction: Double) throws -> CGImage {
        try autoreleasepool {
            let size = BotanicalDrawing.size
            let canvas = PlantCanvas(drawing: drawing(at: fraction)).frame(width: size.width, height: size.height)
            let renderer = ImageRenderer(content: canvas)
            renderer.scale = 2
            guard let image = renderer.cgImage else { throw AnimatedGIF.ExportError.render }
            return image
        }
    }

    func export(to url: URL, onProgress: @MainActor (Double) -> Void) async throws {
        let last = Self.frameCount - 1
        try await AnimatedGIF.write(to: url, frameCount: Self.frameCount, onProgress: onProgress) { index in
            let fraction = Double(index) / Double(last)
            let delay = index == last ? 1.8 : (index == 0 ? 0.45 : Self.duration / Double(last))
            return (try frame(at: fraction), delay)
        }
    }
}

enum AnimatedGIF {
    enum ExportError: LocalizedError {
        case render, encode

        var errorDescription: String? {
            switch self {
            case .render: return "无法绘制导出画面。"
            case .encode: return "无法生成 GIF 动图。"
            }
        }
    }

    // ImageIO encodes each frame off the main actor, retaining only the compressed output
    // here. A cancelled operation never replaces the file selected in the save panel.
    static func write(to url: URL, frameCount: Int, onProgress: @MainActor (Double) -> Void,
                      render: @MainActor (Int) throws -> (CGImage, TimeInterval)) async throws {
        try Task.checkCancellation()
        let data = NSMutableData()
        guard let gif = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, frameCount, nil)
        else { throw ExportError.encode }
        CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for index in 0..<frameCount {
            try Task.checkCancellation()
            let (image, delay) = try await render(index)
            autoreleasepool {
                let properties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]]
                CGImageDestinationAddImage(gif, image, properties as CFDictionary)
            }
            await onProgress(Double(index + 1) / Double(frameCount))
        }
        try Task.checkCancellation()
        guard CGImageDestinationFinalize(gif) else { throw ExportError.encode }
        try Task.checkCancellation()
        try (data as Data).write(to: url, options: .atomic)
    }
}

@MainActor
final class GrowthReplayWindowController: NSObject, NSWindowDelegate, ObservableObject {
    private(set) var window: NSWindow?
    private(set) var savePanel: NSSavePanel?
    @Published private(set) var visible = false
    @Published private(set) var fractionSaved: Double?
    @Published private(set) var savedFileName: String?
    private var exportTask: Task<Void, Never>?

    func show(_ species: Species, variant: PlantVariant, planter: Planter, night: Bool = false) {
        let replay = GrowthReplay(species: species, variant: variant, planter: planter, night: night)
        let window = self.window ?? makeWindow()
        if savePanel == nil && window.attachedSheet == nil && exportTask == nil {
            savedFileName = nil
            window.title = species.name + " · 成长回放"
            window.contentView = NSHostingView(rootView: ReplayView(replay: replay, controller: self))
        }
        NSApp.activate()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        visible = window.occlusionState.contains(.visible)
    }

    private func makeWindow() -> NSWindow {
        let replay = ReplayWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 460),
                                  styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        replay.isReleasedWhenClosed = false
        replay.delegate = self
        replay.center()
        window = replay
        return replay
    }

    func close() {
        savePanel?.cancel(nil)
        window?.close()
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        visible = window?.occlusionState.contains(.visible) ?? false
    }

    func windowWillClose(_ notification: Notification) {
        visible = false
        savePanel = nil
        cancelExport()
        window?.contentView = nil
        window = nil
    }

    func save(_ replay: GrowthReplay) {
        guard let window, savePanel == nil, window.attachedSheet == nil, exportTask == nil else { return }
        let panel = NSSavePanel()
        savePanel = panel
        panel.allowedContentTypes = [.gif]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = replay.species.name + " · " + replay.variant.name(for: replay.species) + ".gif"
        panel.beginSheetModal(for: window) { [weak self, weak window, weak panel] response in
            guard let self, let panel, self.savePanel === panel else { return }
            self.savePanel = nil
            guard response == .OK, let window, self.window === window, let url = panel.url else { return }
            self.beginExport(replay, to: url)
        }
    }

    private func beginExport(_ replay: GrowthReplay, to url: URL) {
        savedFileName = nil
        fractionSaved = 0
        exportTask = Task { [weak self] in
            do {
                try await replay.export(to: url) { fraction in
                    if !Task.isCancelled { self?.fractionSaved = fraction }
                }
                guard !Task.isCancelled else { return }
                self?.savedFileName = url.lastPathComponent
            } catch {
                guard !Task.isCancelled, let window = self?.window else { return }
                let alert = NSAlert()
                alert.messageText = "导出失败"
                alert.informativeText = error.localizedDescription
                alert.beginSheetModal(for: window, completionHandler: nil)
            }
            self?.fractionSaved = nil
            self?.exportTask = nil
        }
    }

    func cancelExport() {
        exportTask?.cancel()
        exportTask = nil
        fractionSaved = nil
    }
}

private final class ReplayWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
private struct ReplayView: View {
    let replay: GrowthReplay
    @ObservedObject var controller: GrowthReplayWindowController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress = 0.0
    @State private var playing = true

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(replay.variant.name(for: replay.species)).font(.headline)
                Spacer()
                Text(replay.planter.name).foregroundStyle(.secondary)
            }
            PlantCanvas(drawing: replay.drawing(at: progress))
                .frame(width: 270, height: 297)
                .background {
                    if replay.night {
                        RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.105, green: 0.145, blue: 0.22))
                    }
                }
            HStack(spacing: 10) {
                Button {
                    if progress >= 1 { progress = 0 }
                    playing.toggle()
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").frame(width: 16)
                }
                .accessibilityLabel(playing ? "暂停回放" : "播放回放")
                Slider(value: $progress, in: 0...1, onEditingChanged: { editing in
                    if editing { playing = false }
                }).accessibilityLabel("回放进度")
                Text("\(Int(progress * 100))%").monospacedDigit().frame(width: 42, alignment: .trailing)
            }
            HStack {
                Button("重播") {
                    progress = 0
                    playing = true
                }
                Spacer()
                if let fraction = controller.fractionSaved {
                    ProgressView(value: fraction).frame(width: 135)
                    Button("取消导出", action: controller.cancelExport)
                } else {
                    if let name = controller.savedFileName {
                        Text("已保存").font(.caption).foregroundStyle(.secondary).help(name)
                    }
                    Button("导出透明 GIF…") { controller.save(replay) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(20)
        .frame(width: 400, height: 460)
        .onChange(of: reduceMotion, initial: true) { _, reduced in
            if reduced { playing = false }
        }
        .task(id: playing && controller.visible) {
            guard playing && controller.visible else { return }
            var previous = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(40)) } catch { return }
                let now = ProcessInfo.processInfo.systemUptime
                progress = min(1, progress + (now - previous) / GrowthReplay.duration)
                previous = now
                if progress == 1 { playing = false; return }
            }
        }
    }
}
