import SwiftUI
import GrowthCore

/// An engraved landscape on a 280 × 138 artboard, shared by the card and its three swatches.
struct CardLandscape: View {
    let design: CardBack

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 280, y: size.height / 138)
            let bounds = CGRect(x: 0, y: 0, width: 280, height: 138)
            let sky: [UInt32]
            switch design {
            case .forest: sky = [0x154942, 0x6FAD90, 0xE6DFA1]
            case .moon: sky = [0x11163D, 0x333871, 0x8576A0]
            case .sunset: sky = [0x60375F, 0xD66D65, 0xFFD696]
            }
            context.fill(Path(bounds), with: .linearGradient(Gradient(colors: sky.map { Color(rgb: $0) }),
                                                             startPoint: .zero, endPoint: pt(0, 105)))
            switch design {
            case .forest:
                sun(in: &context, center: pt(166, 55), radius: 23, color: 0xFFF0BB)
                for layer in 0..<3 {
                    let tone: [UInt32] = [0x609487, 0x326963, 0x154744]
                    var trees = Path()
                    for i in 0...29 {
                        let x = Double(i) * 10 + Double(layer * 3)
                        let ridge = 80 + Double(layer * 22) + 8 * sin(x / 41 + Double(layer))
                        let height = Double(15 + (i * 11 + layer * 7) % 21)
                        for j in 0..<3 {
                            let y = ridge - height + Double(j) * height / 4
                            let w = 3 + Double(j) * 2.7
                            trees.move(to: pt(x, y))
                            trees.addLine(to: pt(x + w, y + height / 2))
                            trees.addLine(to: pt(x - w, y + height / 2))
                            trees.closeSubpath()
                        }
                        trees.addRect(CGRect(x: x - 6, y: ridge - 3, width: 12, height: 100))
                    }
                    context.fill(trees, with: .color(Color(rgb: tone[layer])))
                }
            case .moon:
                let center = pt(140, 68)
                for r in [42.0, 47.0, 69.0, 84.0] {
                    context.stroke(Path(ellipseIn: CGRect(x: 140-r, y: 68-r, width: 2*r, height: 2*r)),
                                   with: .color(Color(rgb: 0xF6DCB4).opacity(0.42)), lineWidth: 0.7)
                }
                let orb = Path(ellipseIn: CGRect(x: 112, y: 40, width: 56, height: 56))
                let shadow = Path(ellipseIn: CGRect(x: 125, y: 33, width: 52, height: 52))
                context.fill(orb.subtracting(shadow), with: .color(Color(rgb: 0xFFF0BC)))
                for i in 0..<12 {
                    let angle = Double(i) * .pi / 6
                    sun(in: &context, center: pt(center.x + 47 * cos(angle), center.y + 47 * sin(angle)),
                        radius: i.isMultiple(of: 3) ? 2.8 : 1.4, color: 0xFFDBA4)
                }
            case .sunset:
                sun(in: &context, center: pt(140, 72), radius: 31, color: 0xFFE3A6)
                context.fill(Path(CGRect(x: 0, y: 82, width: 280, height: 56)),
                             with: .linearGradient(Gradient(colors: [Color(rgb: 0xA35C70), Color(rgb: 0x342F5E)]),
                                                   startPoint: pt(0, 82), endPoint: pt(0, 138)))
                for i in 0..<14 {
                    let width = Double(53 - i * 3)
                    let x = 140 - width / 2 + 4 * sin(Double(i) * 1.7)
                    context.fill(Path(CGRect(x: x, y: Double(82 + i * 4), width: width, height: 2)),
                                 with: .color(Color(rgb: 0xFFDA89).opacity(1 - Double(i) * 0.05)))
                }
                for side in [-1.0, 1.0] {
                    var cliff = Path()
                    for (i, pos) in [pt(0,0), pt(32,4), pt(58,25), pt(80,32), pt(100,58), pt(0,70)].enumerated() {
                        let p = pt(140 + side * (140 - pos.x), 68 + pos.y)
                        if i == 0 { cliff.move(to: p) } else { cliff.addLine(to: p) }
                    }
                    cliff.closeSubpath()
                    context.fill(cliff, with: .color(Color(rgb: 0x352745)))
                }
            }
            for i in 0..<33 {
                let x = Double((23 + i * 71) % 265) + 6
                let y = Double((i * 17) % (design == .moon ? 118 : 57)) + 5
                let radius = i.isMultiple(of: 6) ? 2.7 : 0.8
                var cross = Path()
                cross.addRect(CGRect(x: x - radius, y: y - 0.6, width: 2 * radius, height: 1.2))
                cross.addRect(CGRect(x: x - 0.6, y: y - radius, width: 1.2, height: 2 * radius))
                context.fill(cross, with: .color(Color(rgb: 0xFFF7D1).opacity(0.8)))
            }
            context.stroke(Path(roundedRect: bounds.insetBy(dx: 5, dy: 5), cornerRadius: 6),
                           with: .color(Color(rgb: 0xFFE9AF).opacity(0.60)), lineWidth: 0.7)
        }
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .accessibilityHidden(true)
    }

    private func sun(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: UInt32) {
        let disc = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: disc), with: .color(Color(rgb: color)))
    }
}

struct CardEditorView: View {
    let species: Species
    let onSave: (CardPersonalization) -> Void
    let onCancel: () -> Void
    @State private var nickname: String
    @State private var message: String
    @State private var selected: CardBack

    init(_ species: Species, details: CardPersonalization,
         onSave: @escaping (CardPersonalization) -> Void, onCancel: @escaping () -> Void) {
        self.species = species
        self.onSave = onSave
        self.onCancel = onCancel
        _nickname = State(initialValue: details.nickname)
        _message = State(initialValue: details.message)
        _selected = State(initialValue: details.back)
    }

    private var valid: Bool {
        nickname.count <= CardPersonalization.nicknameLimit && message.count <= CardPersonalization.messageLimit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("编辑纪念卡").font(.title3.bold())
            counter("昵称", text: nickname, limit: CardPersonalization.nicknameLimit)
            TextField(species.name, text: $nickname).accessibilityLabel("昵称")
            counter("卡背寄语", text: message, limit: CardPersonalization.messageLimit)
            TextField("写给这段专注时光", text: $message, axis: .vertical)
                .lineLimit(3...4).accessibilityLabel("卡背寄语")
            Text("卡背样式").font(.callout.weight(.medium))
            HStack(spacing: 8) {
                ForEach(CardBack.allCases) { back in
                    Button {
                        selected = back
                    } label: {
                        VStack(spacing: 4) {
                            CardLandscape(design: back).frame(height: 46)
                                .overlay(RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(selected == back ? Color.accentColor : .clear, lineWidth: 3))
                            Text(back.name).font(.caption).foregroundStyle(selected == back ? Color.accentColor : .primary)
                        }
                    }.buttonStyle(.plain).accessibilityAddTraits(selected == back ? .isSelected : [])
                }
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("取消", action: onCancel).keyboardShortcut(.cancelAction)
                Button("保存") {
                    onSave(CardPersonalization(nickname: nickname, message: message, back: selected))
                }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(22).frame(width: 320, height: 388)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 19))
        .shadow(color: .black.opacity(0.23), radius: 6, y: 5)
    }

    private func counter(_ title: String, text: String, limit: Int) -> some View {
        HStack {
            Text(title).font(.callout.weight(.medium))
            Spacer()
            Text("\(text.count) / \(limit)").font(.caption.monospacedDigit())
                .foregroundStyle(text.count > limit ? Color.red : .secondary)
        }
    }
}
