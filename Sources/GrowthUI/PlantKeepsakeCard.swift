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

enum KeepsakeGrade: Int {
    case dew = 1, gold, starlight

    init(growthCount: Int) {
        switch growthCount {
        case 4...: self = .starlight
        case 2...: self = .gold
        default: self = .dew
        }
    }

    var name: String {
        switch self {
        case .dew: return "初露"
        case .gold: return "流金"
        case .starlight: return "星辉"
        }
    }
}

struct PlantKeepsakeCard: View {
    static let size = CGSize(width: 368, height: 440)
    let keepsake: PlantKeepsake
    var variant: PlantVariant = .original
    var planter: Planter = .terracotta
    var animationPaused = false
    var details = CardPersonalization()
    var onCustomize: ((CardPersonalization) -> Void)?
    var exporter: CardExportSession?
    var exportFrame: CardExportFrame?
    var onClose: (() -> Void)?
    @State private var dragTilt = KeepsakeTilt()
    @State private var reversed = false
    @State private var editing = false
    private var showingBack: Bool { exportFrame?.back ?? reversed }
    private var tilt: KeepsakeTilt { exportFrame?.tilt ?? dragTilt }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    private var grade: KeepsakeGrade { KeepsakeGrade(growthCount: keepsake.growthCount) }
    private var dark: Bool { grade == .starlight || scheme == .dark }
    private var paper: Color {
        switch grade {
        case .dew: return Color(rgb: dark ? 0x1A302C : 0xF6F4E8)
        case .gold: return Color(rgb: dark ? 0x372614 : 0xFFF2D7)
        case .starlight: return Color(rgb: 0x1C1934)
        }
    }
    private var ink: Color {
        if dark { return Color(rgb: 0xFCF6DB) }
        return Color(rgb: grade == .gold ? 0x582F15 : 0x223F35)
    }
    private var detail: Color {
        switch grade {
        case .dew: return Color(rgb: dark ? 0xBBCEC0 : 0x4E6859)
        case .gold: return Color(rgb: dark ? 0xF6D397 : 0x874D1D)
        case .starlight: return Color(rgb: 0xC8C9FB)
        }
    }
    private var foil: LinearGradient {
        let offset = reduceMotion ? 0 : tilt.yaw / 40 + tilt.pitch / 75
        let tones: [UInt32]
        switch grade {
        case .dew: tones = [0x728D80, 0xF4DFBA, 0xA1D8CC, 0xC4B7DB, 0xF9F1CD, 0x85AD99]
        case .gold: tones = [0x985724, 0xFFE698, 0xD48A37, 0xFFF7CC, 0xE9B45D, 0xAE6324]
        case .starlight: tones = [0x74E2FF, 0x6C66DC, 0xEE9BD1, 0xFFDB9B, 0x9780EA, 0x73DDE0]
        }
        return LinearGradient(colors: tones.map { Color(rgb: $0) },
                              startPoint: UnitPoint(x: -0.1 + offset, y: 0.1), endPoint: UnitPoint(x: 1 + offset, y: 0.8))
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = min(1, geometry.size.width / Self.size.width, geometry.size.height / Self.size.height)
            Group {
                if editing, let onCustomize {
                    CardEditorView(keepsake.species, details: details) { updated in
                        onCustomize(updated)
                        editing = false
                        reversed = true
                    } onCancel: { editing = false }
                } else {
                    cardFace
                        .scaleEffect(x: exportFrame?.widthScale ?? 1, y: 1)
                }
            }
            .scaleEffect(scale)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
    }

    private var cardFace: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Label(onClose == nil ? "生长纪念卡" : "纪念卡", systemImage: "leaf")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(detail)
                Spacer()
                HStack(spacing: 3) {
                    ForEach(0..<grade.rawValue, id: \.self) { _ in
                        Image(systemName: "sparkle").font(.system(size: 10))
                    }
                    Text(grade.name).font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(detail)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("闪卡 \(grade.rawValue) 级，" + grade.name)
                if let onClose {
                    actionButton("arrow.triangle.2.circlepath", showingBack ? "查看正面" : "查看卡背") {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.20)) { reversed.toggle() }
                    }
                    if onCustomize != nil {
                        actionButton("pencil", "编辑纪念卡") { editing = true }
                    }
                    if let exporter {
                        CardExportButton(session: exporter) {
                            KeepsakeGIF(keepsake: keepsake, variant: variant, planter: planter, details: details,
                                        dark: scheme == .dark, reducedMotion: reduceMotion)
                        }
                    }
                    actionButton("xmark", "关闭纪念卡", action: onClose)
                }
            }
            .frame(height: 24)
            .overlay {
                if exportFrame == nil {
                    // Reserve the action buttons but let labels and the space between them drag as one strip.
                    CardDragSurface(mode: .moveWindow).help("拖动标题可移动纪念卡")
                        .padding(.trailing, onClose == nil ? 0 : 108)
                }
            }
            if showingBack { backFace } else { frontFace }
        }
        .padding(.horizontal, 21).padding(.vertical, 14)
        .frame(width: 320, height: 388)
        .foregroundStyle(ink)
        .background(paper, in: shape)
        .overlay { shape.strokeBorder(foil, lineWidth: 4).allowsHitTesting(false) }
        .overlay { shape.inset(by: 6).strokeBorder(detail.opacity(0.3), lineWidth: 0.7).allowsHitTesting(false) }
        .overlay {
            if grade == .starlight {
                StarlightFoil(still: reduceMotion || animationPaused, frameTime: exportFrame?.time)
                    .clipShape(shape).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .overlay {
            if exportFrame == nil {
                CardDragSurface(mode: .tilt { translation in
                    if let translation {
                        dragTilt = reduceMotion ? KeepsakeTilt() : KeepsakeTilt(translation: translation)
                    } else {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 1)) {
                            dragTilt = KeepsakeTilt()
                        }
                    }
                })
                .padding(.top, 44)
                .help("按住卡面轻拖可倾斜，松手回正")
            }
        }
        .rotation3DEffect(.degrees(reduceMotion || exportFrame != nil ? 0 : tilt.pitch), axis: (x: 1, y: 0, z: 0), perspective: 0.46)
        .rotation3DEffect(.degrees(reduceMotion || exportFrame != nil ? 0 : tilt.yaw), axis: (x: 0, y: 1, z: 0), perspective: 0.46)
        .shadow(color: .black.opacity(exportFrame == nil ? (dark ? 0.42 : 0.27) : 0), radius: 6, x: -tilt.yaw / 5, y: 5 + tilt.pitch / 5)
        .frame(width: Self.size.width, height: Self.size.height)
        .onChange(of: reduceMotion) { _, _ in dragTilt = KeepsakeTilt() }
    }

    private func actionButton(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 22).background(detail.opacity(0.09), in: Circle())
        }
        .buttonStyle(.plain).help(title).accessibilityLabel(title)
    }

    private var title: String { details.nickname.isEmpty ? keepsake.species.name : details.nickname }

    private var frontFace: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 32, weight: .semibold, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                if variant != .original || !details.nickname.isEmpty {
                    Spacer(minLength: 4)
                    Text(details.nickname.isEmpty ? variant.name(for: keepsake.species) : keepsake.species.name)
                        .font(.callout).foregroundStyle(detail).fixedSize()
                }
            }
            .lineLimit(1).minimumScaleFactor(0.38).frame(height: 39).padding(.top, 3).padding(.bottom, 9)

            specimenField
                .overlay {
                    PlantCanvas(drawing: BotanicalDrawing(keepsake.species, progress: 1, planter: planter,
                                                            motion: SpecimenMotion(phase: exportFrame?.motion ?? 0),
                                                            variant: variant))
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
    }

    private var backFace: some View {
        VStack(spacing: 10) {
            Text(title).font(.system(size: 24, weight: .semibold, design: .serif))
                .lineLimit(1).minimumScaleFactor(0.52)
            CardLandscape(design: details.back).frame(height: 138)
            Spacer(minLength: 0)
            if details.message.isEmpty {
                Text(variant.name(for: keepsake.species) + " · " + planter.name).foregroundStyle(detail)
            } else {
                Text(details.message).font(.system(size: 16, design: .serif)).lineSpacing(3)
                    .lineLimit(4).minimumScaleFactor(0.75).multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            Divider()
            HStack {
                Text(keepsake.species.name)
                Spacer()
                if let date = keepsake.maturedAt {
                    Text("首次养成") + Text(" ") + Text(date, format: Date.FormatStyle(date: .long, time: .omitted,
                                                                               locale: Locale(identifier: "zh_CN")))
                } else {
                    Text("首次养成日期未记录")
                }
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(detail)
        }.padding(.vertical, 8).frame(maxWidth: .infinity, maxHeight: .infinity)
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
            let colors: [UInt32]
            switch grade {
            case .dew:
                colors = dark ? [0x25483F, 0x50665A, 0x344953, 0x313E48]
                              : [0xC0CDD0, 0xDAE4CA, 0xF9E9BD, 0xCCD9CF, 0xDDCFE0]
            case .gold:
                colors = dark ? [0x66421E, 0xB47D3E, 0x73432D, 0x4D301D]
                              : [0xCF8543, 0xFBD792, 0xFFEEBD, 0xE6AA5B, 0xB86334]
            case .starlight:
                colors = [0x142840, 0x28516A, 0x494B88, 0x4C2F63, 0x281F4F]
            }
            context.fill(field, with: .linearGradient(Gradient(colors: colors.map { Color(rgb: $0) }),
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
            if grade != .dew {
                let engraving = Path(ellipseIn: disc.insetBy(dx: -8, dy: -8))
                context.stroke(engraving, with: .color(.white.opacity(0.67)),
                               style: StrokeStyle(lineWidth: 3, dash: [0.8, 4.3], dashPhase: offset / 8))
                context.stroke(Path(ellipseIn: disc.insetBy(dx: -12, dy: -12)),
                               with: .color(.white.opacity(0.5)), lineWidth: 0.8)
            }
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

/// Only this thin overlay is redrawn as time passes. The illustration and type stay cached.
private struct StarlightFoil: View {
    let still: Bool
    let frameTime: Double?

    var body: some View {
        if let frameTime {
            foil(seconds: frameTime)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: still)) { timeline in
                foil(seconds: still ? 0 : timeline.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func foil(seconds: Double) -> some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let track = Path(roundedRect: bounds.insetBy(dx: 2.5, dy: 2.5), cornerRadius: 16.5)
            let travel = (seconds * 28).truncatingRemainder(dividingBy: 240)
            context.stroke(track, with: .color(.white.opacity(0.87)),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 10], dashPhase: -travel))
            for i in 0..<5 {
                let white = Color.white.opacity(0.90 - 0.16 * Double(i))
                context.stroke(track, with: .color(white),
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [7, 233],
                                       dashPhase: -travel * 4 + Double(i * 8)))
            }
            // The highlight crosses the face for a little over a second, then rests.
            let pass = seconds.truncatingRemainder(dividingBy: 5.8) / 1.4
            if pass < 1, !still {
                let x = -180 + pass * (size.width + 360)
                let sheen = Gradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: Color(rgb: 0x89DEFC).opacity(0.14), location: 0.35),
                    .init(color: .white.opacity(0.36), location: 0.5),
                    .init(color: .clear, location: 0.55),
                    .init(color: Color(rgb: 0xFFACE3).opacity(0.18), location: 0.68),
                    .init(color: .clear, location: 1)
                ])
                context.fill(Path(bounds), with: .linearGradient(sheen, startPoint: pt(x - 60, bounds.midY - 21),
                                                                 endPoint: pt(x + 60, bounds.midY + 21)))
            }
            for (i, anchor) in [pt(0.18,0.33), pt(0.78,0.62), pt(0.82,0.38), pt(0.16,0.60)].enumerated() {
                let shimmer = (1 + sin(seconds * 2.7 + Double(i) * 2.3)) / 2
                let point = pt(anchor.x * size.width, anchor.y * size.height)
                var ray = Path()
                for index in 0..<8 {
                    let angle = Double(index) * .pi / 4
                    let radius = index.isMultiple(of: 2) ? 3 + 6 * shimmer : 1.3
                    let end = pt(point.x + cos(angle) * radius, point.y + sin(angle) * radius)
                    if index == 0 { ray.move(to: end) } else { ray.addLine(to: end) }
                }
                ray.closeSubpath()
                context.fill(ray, with: .color(.white.opacity(0.35 + 0.60 * shimmer)))
            }
        }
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

extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double(rgb >> 16) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
