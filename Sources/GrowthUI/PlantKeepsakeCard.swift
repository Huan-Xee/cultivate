import AppKit
import GrowthCore
import SwiftUI

struct KeepsakeTilt: Equatable {
    let pitch: Double
    let yaw: Double

    init(translation: CGSize = .zero) {
        // The radius limits diagonal drags to the same ten degrees as horizontal ones.
        let divisor = max(10, hypot(translation.width, translation.height) / 10)
        pitch = -translation.height / divisor
        yaw = translation.width / divisor
    }
}

struct PlantKeepsakeCard: View {
    static let size = CGSize(width: 368, height: 440)
    let keepsake: PlantKeepsake
    var onClose: (() -> Void)?
    @State private var tilt = KeepsakeTilt()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { scheme == .dark }
    private var paper: Color { dark ? Color(rgb: 0x1A302C) : Color(rgb: 0xF6F4E8) }
    private var ink: Color { dark ? Color(rgb: 0xFCF6DB) : Color(rgb: 0x223F35) }
    private var detail: Color { dark ? Color(rgb: 0xBBCEC0) : Color(rgb: 0x4E6859) }
    private var foil: LinearGradient {
        let offset = reduceMotion ? 0 : tilt.yaw / 40 + tilt.pitch / 75
        return LinearGradient(colors: [Color(rgb: 0x728D80), Color(rgb: 0xF4DFBA), Color(rgb: 0xA1D8CC),
                                        Color(rgb: 0xC4B7DB), Color(rgb: 0xF9F1CD), Color(rgb: 0x85AD99)],
                              startPoint: UnitPoint(x: -0.1 + offset, y: 0.1), endPoint: UnitPoint(x: 1 + offset, y: 0.8))
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = min(1, geometry.size.width / Self.size.width, geometry.size.height / Self.size.height)
            cardFace
                .scaleEffect(scale)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
    }

    private var cardFace: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label("生长纪念卡", systemImage: "leaf")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(detail)
                Spacer()
                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                            .frame(width: 22, height: 22).background(detail.opacity(0.09), in: Circle())
                    }
                    .buttonStyle(.plain).help("关闭纪念卡").accessibilityLabel("关闭纪念卡")
                }
            }
            .frame(height: 24)
            .background(CardDragSurface(mode: .moveWindow).help("拖动标题可移动纪念卡"))
            Text(keepsake.species.name)
                .font(.system(size: 32, weight: .semibold, design: .serif))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 3).padding(.bottom, 9)

            specimenField
                .overlay {
                    PlantCanvas(drawing: BotanicalDrawing(keepsake.species, progress: 1))
                        .frame(width: 175, height: 193)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 193)
            HStack(spacing: 10) {
                dateField(keepsake.species.isDiorama ? "首次开始" : "首次种植", date: keepsake.firstPlantedAt)
                dateField(keepsake.species.isDiorama ? "首次养成" : "首次成熟", date: keepsake.maturedAt)
            }
            .padding(.vertical, 12)
            Rectangle().fill(detail.opacity(0.27)).frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("成长次数").font(.system(size: 12, weight: .medium)).foregroundStyle(detail)
                Spacer()
                Text(keepsake.growthCount, format: .number)
                    .font(.system(size: 23, weight: .medium, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.48)
                Text("次").font(.caption).foregroundStyle(detail)
            }
            .padding(.top, 7)
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 21).padding(.vertical, 14)
        .frame(width: 320, height: 388)
        .foregroundStyle(ink)
        .background(paper, in: shape)
        .overlay { shape.strokeBorder(foil, lineWidth: 4).allowsHitTesting(false) }
        .overlay { shape.inset(by: 6).strokeBorder(detail.opacity(0.3), lineWidth: 0.7).allowsHitTesting(false) }
        .overlay {
            CardDragSurface(mode: .tilt { translation in
                if let translation {
                    tilt = reduceMotion ? KeepsakeTilt() : KeepsakeTilt(translation: translation)
                } else {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 1)) {
                        tilt = KeepsakeTilt()
                    }
                }
            })
            .padding(.top, 44)
            .help("按住卡面轻拖可倾斜，松手回正")
        }
        .rotation3DEffect(.degrees(reduceMotion ? 0 : tilt.pitch), axis: (x: 1, y: 0, z: 0), perspective: 0.46)
        .rotation3DEffect(.degrees(reduceMotion ? 0 : tilt.yaw), axis: (x: 0, y: 1, z: 0), perspective: 0.46)
        .shadow(color: .black.opacity(dark ? 0.42 : 0.27), radius: 6, x: -tilt.yaw / 5, y: 5 + tilt.pitch / 5)
        .frame(width: Self.size.width, height: Self.size.height)
        .onChange(of: reduceMotion) { _, _ in tilt = KeepsakeTilt() }
    }

    private func dateField(_ title: String, date: Date?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(detail)
            if let date {
                Text(date, format: Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: "zh_CN")))
                    .monospacedDigit()
            } else {
                Text("未记录").foregroundStyle(detail)
            }
        }
        .font(.system(size: 14, weight: .medium))
        .lineLimit(1).minimumScaleFactor(0.72)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var specimenField: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let field = Path(roundedRect: bounds, cornerRadius: 10)
            context.clip(to: field)
            let offset = reduceMotion ? 0 : tilt.yaw * 6 - tilt.pitch * 2
            let start = CGPoint(x: -45 + offset, y: 0)
            let end = CGPoint(x: size.width + 45 + offset, y: size.height * 0.68)
            let colors = dark ? [0x25483F, 0x50665A, 0x344953, 0x313E48]
                              : [0xC0CDD0, 0xDAE4CA, 0xF9E9BD, 0xCCD9CF, 0xDDCFE0]
            context.fill(field, with: .linearGradient(Gradient(colors: colors.map { Color(rgb: UInt32($0)) }),
                                                        startPoint: start, endPoint: end))
            // Guilloché lines near the edges and a thin foil medallion behind the specimen.
            var lines = Path()
            for inset in stride(from: -24, through: 130, by: 5) {
                let y = CGFloat(inset)
                lines.move(to: CGPoint(x: -14, y: y))
                lines.addQuadCurve(to: CGPoint(x: size.width * 0.65, y: -35), control: CGPoint(x: 40, y: y + 18))
                lines.move(to: CGPoint(x: size.width + 14, y: size.height - y))
                lines.addQuadCurve(to: CGPoint(x: size.width * 0.35, y: size.height + 35),
                                   control: CGPoint(x: size.width - 40, y: size.height - y - 18))
            }
            context.stroke(lines, with: .color(.white.opacity(dark ? 0.13 : 0.41)), lineWidth: 0.65)
            let radius: CGFloat = 76
            let disc = CGRect(x: bounds.midX - radius, y: bounds.midY - radius, width: 2 * radius, height: 2 * radius)
            context.fill(Path(ellipseIn: disc), with: .color(paper.opacity(0.26)))
            context.stroke(Path(ellipseIn: disc), with: .color(.white.opacity(0.66)), lineWidth: 1)
            context.stroke(Path(ellipseIn: disc.insetBy(dx: -3, dy: -3)), with: .color(detail.opacity(0.3)), lineWidth: 0.6)
            for (x, y, r) in [(0.13, 0.70, 4.8), (0.84, 0.23, 6.0), (0.89, 0.28, 2.3)] {
                let cx = size.width * x, cy = size.height * y
                var star = Path()
                star.move(to: CGPoint(x: cx, y: cy - r))
                for (dx, dy) in [(0.24,-0.24), (1,0), (0.24,0.24), (0,1), (-0.24,0.24), (-1,0), (-0.24,-0.24)] {
                    star.addLine(to: CGPoint(x: cx + dx * r, y: cy + dy * r))
                }
                star.closeSubpath()
                context.fill(star, with: .color(.white.opacity(0.80)))
            }
        }
        .accessibilityHidden(true)
    }
}

// Window-space deltas stay stable as the hosting SwiftUI view tilts beneath the pointer.
private struct CardDragSurface: NSViewRepresentable {
    enum Mode { case moveWindow, tilt((CGSize?) -> Void) }
    let mode: Mode

    final class Surface: NSView {
        var mode: Mode = .moveWindow
        var origin: CGPoint?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            switch mode {
            case .moveWindow:
                guard let window else { return }
                let point = event.locationInWindow
                origin = CGPoint(x: point.x / window.frame.width, y: point.y / window.frame.height)
            case .tilt: origin = event.locationInWindow
            }
        }
        override func mouseDragged(with event: NSEvent) {
            guard let origin else { return }
            switch mode {
            case .moveWindow:
                guard let panel = window as? KeepsakeWindow else { return }
                let pointer = panel.convertPoint(toScreen: event.locationInWindow)
                panel.keepOnDesktop(pointer: pointer, grab: origin)
            case .tilt(let update):
                update(CGSize(width: event.locationInWindow.x - origin.x, height: origin.y - event.locationInWindow.y))
            }
        }
        override func mouseUp(with event: NSEvent) {
            origin = nil
            if case .tilt(let update) = mode { update(nil) }
        }
        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(bounds, cursor: .openHand)
        }
    }

    func makeNSView(context: Context) -> Surface {
        let view = Surface()
        view.setAccessibilityElement(false)
        view.mode = mode
        return view
    }
    func updateNSView(_ view: Surface, context: Context) { view.mode = mode }
}

private extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
