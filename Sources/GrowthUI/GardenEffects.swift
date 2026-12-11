import Foundation
import GrowthCore
import SwiftUI

/// The owner supplies a new view identity for each encounter. Frame work ends
/// with the event, even if the overlay stays mounted until the next tick.
struct GardenEffectView: View {
    let visitor: GardenVisitor?
    let secret: GardenSecret?
    let planter: Planter?
    let progress: Double
    @State private var startedAt: TimeInterval?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var effect: GardenEffect? {
        if let visitor { return .visitor(visitor) }
        if let secret { return .secret(secret) }
        if let planter, planter != .terracotta { return .planter(planter) }
        return nil
    }

    var body: some View {
        ZStack {
            Color.clear
            if let effect, let startedAt {
                if reduceMotion {
                    GardenEffectFrame(effect: effect, progress: progress, phase: 0.5)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 24)) { _ in
                        let elapsed = ProcessInfo.processInfo.systemUptime - startedAt
                        GardenEffectFrame(effect: effect, progress: progress, phase: elapsed / effect.duration)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: effect) {
            startedAt = nil
            guard let effect else { return }
            startedAt = ProcessInfo.processInfo.systemUptime
            do {
                try await Task.sleep(for: .seconds(effect.duration))
                startedAt = nil
            } catch { /* Disappeared or replaced by a new event. */ }
        }
    }
}

enum GardenEffect: Equatable {
    case visitor(GardenVisitor)
    case secret(GardenSecret)
    case planter(Planter)

    var duration: Double {
        switch self {
        case .visitor: return 9.5
        case .secret: return 8
        case .planter: return 4.5
        }
    }
}

struct GardenEffectFrame: View {
    let effect: GardenEffect
    let progress: Double
    let phase: Double

    var body: some View {
        Canvas { context, size in
            guard phase > 0, phase < 1 else { return }
            context.concatenate(PlantCanvas.transform(fitting: size))
            context.opacity *= ease(phase, 0, 0.09) * (1 - ease(phase, 0.87, 1))
            let art = BotanicalDrawing { drawing in
                switch effect {
                case .visitor(let visitor):
                    drawing.drawVisitor(visitor, phase: phase, growth: min(1, max(0, progress)))
                case .secret(let secret):
                    drawing.drawSecret(secret, phase: phase)
                case .planter(let planter):
                    drawing.drawGrowthEffect(planter, phase: phase)
                }
            }
            art.draw(in: context)
        }
    }
}

struct VisitorIcon: View {
    let visitor: GardenVisitor

    var body: some View {
        let artwork = BotanicalDrawing { drawing in
            drawing.visitorPortrait(visitor, at: pt(32, 32), scale: 2.5, facing: 1, wing: 1, bob: 0)
        }
        PlantCanvas(drawing: artwork, viewport: CGRect(x: 0, y: 0, width: 64, height: 64))
    }
}

struct SecretIcon: View {
    let secret: GardenSecret

    var body: some View {
        let artwork = BotanicalDrawing { drawing in
            drawing.secretPortrait(secret, at: pt(32, 32), scale: 2.5)
        }
        PlantCanvas(drawing: artwork, viewport: CGRect(x: 0, y: 0, width: 64, height: 64))
    }
}

struct EventSprite {
    let pixels: PixelStamp
    let colors: [UInt32]

    init(_ rows: [String], _ colors: [UInt32]) {
        pixels = PixelStamp(rows)
        self.colors = colors
    }
}

extension BotanicalDrawing {
    mutating func sprite(_ image: EventSprite, at center: CGPoint, scale: Double,
                         facing: Double = 1, angle: Double = 0) {
        stamp(image.pixels, at: center, cell: CGSize(width: scale * facing, height: scale),
              anchor: pt(0.5, 0.5), palette: image.colors, angle: angle)
    }

    mutating func spark(at center: CGPoint, radius: Double, ink: UInt32, brightness: Double = 1) {
        guard radius >= 1, brightness > 0 else { return }
        let x = center.x.rounded(), y = center.y.rounded()
        let r = radius.rounded()
        var cross = Path(CGRect(x: x - r, y: y - 1, width: r * 2, height: 2))
        cross.addRect(CGRect(x: x - 1, y: y - r, width: 2, height: r * 2))
        if r > 3 { cross.addRect(CGRect(x: x - 2, y: y - 2, width: 4, height: 4)) }
        fill(cross, ink, opacity: brightness)
        fill(Path(CGRect(x: x - 1, y: y - 1, width: 2, height: 2)), 0xFFFFED, opacity: brightness)
    }
}
