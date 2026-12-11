import SwiftUI
import GrowthCore

struct ControlsView: View {
    private static let specimens = Dictionary(uniqueKeysWithValues: Species.allCases.map {
        ($0, BotanicalDrawing($0, progress: 1))
    })
    private static let planters = Dictionary(uniqueKeysWithValues: Planter.allCases.map {
        ($0, BotanicalDrawing(potOnly: $0))
    })
    @State private var showingPots = false
    @ObservedObject var model: GardenModel
    let scaleSettings: PlantScaleSettings
    let onShowKeepsake: (Species) -> Void
    let onOpenCabinet: () -> Void
    let onScaleTracking: (Bool) -> Void
    @Environment(\.colorScheme) private var appearance
    private var accent: Color {
        appearance == .dark ? Color(red: 0.65, green: 0.81, blue: 0.65) : Color(red: 0.22, green: 0.40, blue: 0.29)
    }

    var body: some View {
        let garden = model.garden
        let current = garden.selected
        let progress = garden.progress(of: current)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(current.name).font(.system(size: 24, weight: .medium, design: .serif))
                Spacer()
                if progress >= 1 {
                    Button(current.isDiorama ? "再养一景" : "再种一盆", action: model.replant)
                        .controlSize(.small)
                        .disabled(!garden.canReplant(current))
                        .help(garden.active == nil ? "从头养成" + current.name : "请先结束本次计时")
                } else {
                    Text(current.isDiorama ? (progress == 0 ? "起点" : "养成中") : (progress == 0 ? "种子" : "生长中"))
                        .font(.callout).foregroundStyle(accent)
                }
            }
            VStack(spacing: 6) {
                ProgressView(value: progress).tint(accent)
                HStack {
                    Text("成熟度")
                    Spacer()
                    if progress >= 1 {
                        Text(current.isDiorama ? "轻点微景观播放动作" : "轻点植株播放动作")
                    }
                    Text("\(Int(progress*100))%").monospacedDigit()
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(clockText(garden.active?.elapsed ?? 0))
                        .font(.system(size: 33, weight: .regular, design: .rounded)).monospacedDigit()
                        .accessibilityLabel("本次计时 " + clockText(garden.active?.elapsed ?? 0))
                    Spacer()
                    Text(garden.active == nil ? "待开始" : (model.clock.running ? "计时中" : "已暂停"))
                        .font(.callout).foregroundStyle(.secondary)
                }
                HStack {
                    Text("累计专注 " + clockText(model.clock.focusSeconds))
                        .monospacedDigit().font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("totalFocusTime")
                    Spacer()
                    Button("打开收藏柜…", action: onOpenCabinet).font(.caption).buttonStyle(.link)
                }
            }
            HStack(spacing: 8) {
                Button(action: model.primary) {
                    Label(model.primaryTitle, systemImage: model.clock.running ? "pause.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Color(red: 0.29, green: 0.46, blue: 0.34))
                if garden.active != nil {
                    Button("结束", action: model.finish).buttonStyle(.bordered)
                }
            }
            .controlSize(.large)
            if garden.active == nil, let previous = garden.history.last {
                Text("上次 · \(previous.plant.name)  \(previous.elapsed < 1 ? "不足 1 秒" : clockText(previous.elapsed))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            PlantScaleControl(settings: scaleSettings, onTracking: onScaleTracking).tint(accent)
            Picker("收藏", selection: $showingPots) {
                Text("我的植物").tag(false)
                Text("我的花盆").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden()
            if showingPots {
                planterShelf
            } else {
                Text("\(garden.collection.count) / \(Species.allCases.count) 已收藏").font(.caption).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
                    ForEach(Species.allCases) { plant in
                        plantTile(plant, in: garden)
                    }
                }
                if garden.active != nil { Text("结束本次计时后可换植物").font(.caption).foregroundStyle(.secondary) }
            }
            if let error = model.storageMessage { Text(error).font(.caption).foregroundStyle(.red) }
        }
        .padding(20).frame(width: 284).fixedSize(horizontal: true, vertical: true)
    }

    private func plantTile(_ plant: Species, in garden: Garden) -> some View {
        let unlocked = garden.unlocked.contains(plant)
        let selected = garden.selected == plant
        return VStack(spacing: 0) {
            Button { model.select(plant) } label: {
                VStack(spacing: 4) {
                    PlantCanvas(drawing: Self.specimens[plant]!)
                        .frame(width: 42, height: 46)
                        .saturation(unlocked ? 1 : 0.8).opacity(unlocked ? 1 : 0.72)
                    HStack(spacing: 3) {
                        if !unlocked { Image(systemName: "lock.fill").font(.system(size: 9)) }
                        Text(plant.name).font(.caption)
                    }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!unlocked || garden.active != nil)
            .accessibilityIdentifier("place-" + plant.rawValue)
            .help(unlocked ? (garden.active == nil ? "摆放" + plant.name : "结束本次计时后可换植物")
                  : "养成熟" + (plant.predecessor?.name ?? "") + "后解锁")

            if garden.collection.contains(plant) {
                Divider().padding(.horizontal, 7)
                Button { onShowKeepsake(plant) } label: {
                    Label("纪念卡", systemImage: "photo.on.rectangle")
                        .font(.caption).foregroundStyle(accent)
                        .frame(maxWidth: .infinity).padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看" + plant.name + "纪念卡")
                .accessibilityIdentifier("keepsake-" + plant.rawValue)
            }
        }
        .background(RoundedRectangle(cornerRadius: 9).fill(accent.opacity(selected ? 0.11 : 0.035)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(accent.opacity(selected ? 0.5 : 0.13))
            .allowsHitTesting(false))
    }

    private var planterShelf: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
            ForEach(Planter.allCases) { pot in
                let available = model.clock.canUse(pot)
                let selected = model.garden.planter == pot
                Button { model.selectPlanter(pot) } label: {
                    VStack(spacing: 4) {
                        PlantCanvas(drawing: Self.planters[pot]!, viewport: BotanicalDrawing.planterViewport)
                            .frame(width: 56, height: 32)
                        Text(pot.name).font(.caption)
                        if available {
                            Text(selected ? "使用中" : "可使用").font(.caption2)
                        } else {
                            Label("\(pot.unlockMinutes) 分钟", systemImage: "lock.fill").font(.caption2)
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(accent.opacity(selected ? 0.12 : 0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(accent.opacity(selected ? 0.5 : 0.13)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(!available)
                .help(available ? "使用" + pot.name : "累计专注 \(pot.unlockMinutes) 分钟后解锁")
            }
        }
    }
}

private struct PlantScaleControl: View {
    @ObservedObject var settings: PlantScaleSettings
    let onTracking: (Bool) -> Void
    @State private var draft: String?
    @FocusState private var editing: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text("画面缩放").font(.callout)
            Slider(value: Binding(
                get: { Double(settings.percent) },
                set: { value in
                    draft = nil
                    settings.setPercent(Int(value.rounded()))
                }
            ), in: Double(PlantScaleSettings.range.lowerBound)...Double(PlantScaleSettings.range.upperBound),
               onEditingChanged: onTracking)
            .accessibilityLabel("画面缩放")
            .accessibilityValue("\(settings.percent)%")
            .accessibilityIdentifier("plantScaleSlider")
            HStack(spacing: 2) {
                TextField("缩放百分比", text: Binding(
                    get: { draft ?? String(settings.percent) },
                    set: { draft = $0 }
                ))
                .labelsHidden().multilineTextAlignment(.trailing).monospacedDigit()
                .frame(width: 42)
                .focused($editing)
                .onSubmit { commit(); editing = false }
                .onChange(of: editing) { _, focused in
                    if !focused { commit() }
                }
                .accessibilityLabel("缩放百分比")
                .accessibilityIdentifier("plantScaleField")
                Text("%").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
        .help("可缩放至 \(PlantScaleSettings.range.lowerBound)%–\(PlantScaleSettings.range.upperBound)%")
    }

    private func commit() {
        if let draft { settings.applyInput(draft) }
        draft = nil
    }
}
