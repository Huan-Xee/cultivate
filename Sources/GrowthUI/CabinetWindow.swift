import AppKit
import Combine
import GrowthCore
import SwiftUI

@MainActor
final class CabinetWindowController: NSObject, NSWindowDelegate {
    private(set) var window: NSWindow?
    private let model: GardenModel
    private let display: ProgressDisplayPreferences
    private let showCard: (Species, PlantVariant?, Planter?) -> Void
    let replay = GrowthReplayWindowController()
    var onOpenGallery: (() -> Void)?
    var onPlace: (() -> Void)?

    init(model: GardenModel, display: ProgressDisplayPreferences,
         showCard: @escaping (Species, PlantVariant?, Planter?) -> Void) {
        self.model = model
        self.display = display
        self.showCard = showCard
    }

    func show() {
        if window == nil {
            let cabinet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 830, height: 625),
                                   styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                   backing: .buffered, defer: false)
            cabinet.title = "收藏柜"
            cabinet.contentMinSize = NSSize(width: 660, height: 490)
            cabinet.isReleasedWhenClosed = false
            cabinet.contentView = NSHostingView(rootView: CabinetView(model: model, showCard: showCard,
                                                                      replay: replay, night: display.lighting.isNight(),
                                                                      onGallery: { [weak self] in self?.onOpenGallery?() }) { [weak self] in
                guard let self else { return }
                self.onPlace?()
            })
            cabinet.center()
            cabinet.setFrameAutosaveName("GrowthCollectionCabinet")
            cabinet.delegate = self
            window = cabinet
        }
        NSApp.activate()
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { window = nil }
    func close() {
        replay.close()
        window?.close()
    }
}

// A running session publishes ten ticks per second. Redraw the cabinet only when its inventory changes.
private struct CabinetInventory: Equatable {
    let selected: Species
    let planter: Planter
    let unlocked: Set<Species>
    let collection: Set<Species>
    let pots: Set<Planter>
    let activePlant: Species?
    let counts: [Species: Int]
    let mutations: Set<Species>
    let appearances: [Species: PlantVariant]
    let displays: [DisplaySpecimen]

    init(_ clock: GardenClock) {
        let garden = clock.garden
        selected = garden.selected
        planter = garden.planter
        unlocked = garden.unlocked
        collection = garden.collection
        pots = Set(Planter.allCases.filter(clock.canUse))
        activePlant = garden.active?.plant
        counts = Dictionary(uniqueKeysWithValues: garden.collection.map { ($0, garden.growthCount(for: $0)) })
        mutations = Set(garden.collection.filter { garden.canUse(.mutation, for: $0) })
        appearances = Dictionary(uniqueKeysWithValues: garden.collection.map { ($0, garden.variant(for: $0)) })
        displays = garden.displays
    }
}

private struct CabinetView: View {
    let model: GardenModel
    let showCard: (Species, PlantVariant?, Planter?) -> Void
    let replay: GrowthReplayWindowController
    let onGallery: () -> Void
    let onPlace: () -> Void
    @State private var inventory: CabinetInventory
    @State private var species: Species
    @State private var pot: Planter
    @State private var variant: PlantVariant
    @State private var night: Bool
    @State private var storageMessage: String?
    @Environment(\.colorScheme) private var scheme
    private static let pots = Dictionary(uniqueKeysWithValues: Planter.allCases.map { ($0, BotanicalDrawing(potOnly: $0)) })

    @MainActor init(model: GardenModel, showCard: @escaping (Species, PlantVariant?, Planter?) -> Void,
                    replay: GrowthReplayWindowController, night: Bool, onGallery: @escaping () -> Void, onPlace: @escaping () -> Void) {
        self.model = model
        self.showCard = showCard
        self.replay = replay
        self.onGallery = onGallery
        self.onPlace = onPlace
        _night = State(initialValue: night)
        _inventory = State(initialValue: CabinetInventory(model.clock))
        _species = State(initialValue: model.garden.selected)
        _pot = State(initialValue: model.garden.planter)
        _variant = State(initialValue: model.garden.variant(for: model.garden.selected))
    }

    private var accent: Color {
        scheme == .dark ? Color(red: 0.65, green: 0.82, blue: 0.70) : Color(red: 0.20, green: 0.40, blue: 0.30)
    }

    private var count: Int { inventory.counts[species, default: 0] }
    private var collected: Bool { inventory.collection.contains(species) }
    private func available(_ style: PlantVariant) -> Bool {
        inventory.unlocked.contains(species) && (style == .mutation ? inventory.mutations.contains(species) : count >= style.requiredMaturities)
    }
    private var hiddenMutation: Bool { variant == .mutation && !available(.mutation) }
    private var canDisplay: Bool {
        collected && inventory.pots.contains(pot) && available(variant)
    }

    private var displayMatch: DisplaySpecimen? {
        inventory.displays.first { $0.species == species && $0.variant == variant && $0.planter == pot }
    }

    private var restrictions: [String] {
        var result = [String]()
        if !inventory.unlocked.contains(species), let previous = species.predecessor {
            result.append("养成熟" + previous.name + "后解锁" + species.name)
        }
        if !inventory.pots.contains(pot) { result.append("累计专注 \(pot.unlockMinutes) 分钟解锁" + pot.name) }
        if hiddenMutation { result.append("每次养成有 1/8 机会发现变异，第 6 次必得") }
        else if variant.requiredMaturities > count { result.append("第 \(variant.requiredMaturities) 次养成后解锁此外观") }
        if let active = inventory.activePlant, active != species { result.append("结束本次计时后可更换植物") }
        return result
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("我的收藏").font(.title3.bold())
                Text("\(inventory.collection.count) / \(Species.allCases.count) 已养成").font(.caption).foregroundStyle(.secondary)
                Divider()
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(Species.allCases) { plant in
                            Button {
                                species = plant
                                variant = inventory.appearances[plant] ?? .original
                            } label: {
                                HStack {
                                    Image(systemName: inventory.collection.contains(plant) ? "leaf.fill" :
                                            (inventory.unlocked.contains(plant) ? "leaf" : "lock"))
                                        .frame(width: 16).foregroundStyle(accent)
                                    Text(plant.name)
                                    Spacer()
                                }
                                .padding(8).contentShape(Rectangle())
                                .background(RoundedRectangle(cornerRadius: 6).fill(accent.opacity(species == plant ? 0.16 : 0)))
                            }.buttonStyle(.plain)
                            .accessibilityLabel(plant.name + (inventory.unlocked.contains(plant) ? "" : "，未解锁"))
                            .accessibilityAddTraits(species == plant ? .isSelected : [])
                        }
                    }
                }
                Button(action: onGallery) {
                    Label("奇遇图鉴", systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                if !inventory.displays.isEmpty {
                    Divider()
                    Menu("展示盆 · \(inventory.displays.count)") {
                        ForEach(inventory.displays) { item in
                            Menu(item.species.name + " · " + item.variant.name(for: item.species) + " · " + item.planter.name) {
                                Button("设为计时盆") { model.promoteDisplay(item.id); onPlace() }
                                    .disabled(inventory.activePlant != nil)
                                Button("收起这盆") { model.removeDisplay(item.id) }
                            }
                        }
                    }
                }
            }.padding(14).frame(width: 166).background(.bar)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(species.name).font(.system(size: 27, weight: .medium, design: .serif))
                            Spacer()
                            if collected {
                                Button("成长回放") { replay.show(species, variant: variant, planter: pot, night: night) }
                                    .disabled(!canDisplay)
                                Button("查看纪念卡") {
                                    showCard(species, canDisplay ? variant : nil, canDisplay ? pot : nil)
                                }
                            }
                        }
                        HStack(spacing: 14) {
                            preview
                            appearances
                        }.frame(height: 276)
                        Text("试配花盆").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                            ForEach(Planter.allCases) { option in
                                Button { pot = option } label: {
                                    VStack(spacing: 4) {
                                        PlantCanvas(drawing: Self.pots[option]!, viewport: BotanicalDrawing.planterViewport)
                                            .frame(width: 54, height: 31)
                                        HStack(spacing: 2) {
                                            if !inventory.pots.contains(option) { Image(systemName: "lock").font(.caption2) }
                                            Text(option.name).font(.caption)
                                        }
                                    }.padding(.vertical, 5).frame(maxWidth: .infinity).contentShape(Rectangle())
                                    .background(RoundedRectangle(cornerRadius: 7).fill(accent.opacity(pot == option ? 0.13 : 0.035)))
                                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(accent.opacity(pot == option ? 0.65 : 0.13)))
                                }.buttonStyle(.plain)
                                .accessibilityLabel(option.name + (inventory.pots.contains(option) ? "" : "，未解锁"))
                                .accessibilityAddTraits(pot == option ? .isSelected : [])
                            }
                        }
                    }.padding(18)
                }
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("计时盆 · " + inventory.selected.name + " / " + inventory.planter.name).font(.callout)
                        ForEach(restrictions, id: \.self) { Text($0).foregroundStyle(.secondary).font(.caption) }
                        if let storageMessage { Text(storageMessage).foregroundStyle(.red).font(.caption) }
                    }
                    Spacer()
                    if let match = displayMatch {
                        Button("收起展示盆") { model.removeDisplay(match.id) }
                    } else {
                        Button("加为展示盆") {
                            if model.addDisplay(species, variant: variant, in: pot) { onPlace() }
                        }
                        .disabled(!canDisplay)
                        .help(canDisplay ? "在计时盆旁另摆一盆，独立拖动" : "养成一次并解锁外观和花盆后可展示")
                    }
                    Button("摆到桌面") {
                        if model.place(species, in: pot, variant: variant) { onPlace() }
                    }
                        .buttonStyle(.borderedProminent).disabled(!restrictions.isEmpty)
                        .help("设为计时盆，按当前实际进度显示")
                }.padding(14)
            }
        }
        .tint(accent)
        .onReceive(model.$clock.map(CabinetInventory.init).removeDuplicates()) { inventory = $0 }
        .onReceive(model.$storageMessage) { storageMessage = $0 }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(night ? Color(red: 0.105, green: 0.145, blue: 0.22) : Color(red: 0.93, green: 0.94, blue: 0.88))
            if hiddenMutation {
                VStack(spacing: 12) {
                    Image(systemName: "sparkles").font(.largeTitle)
                    Text("还要养成至多 \(max(1, 6-count)) 次")
                    PlantCanvas(drawing: Self.pots[pot]!, viewport: BotanicalDrawing.planterViewport)
                        .frame(width: 100, height: 57)
                }.foregroundStyle(night ? Color.white : accent)
            } else {
                PlantCanvas(drawing: BotanicalDrawing(species, progress: 1, planter: pot, variant: variant, night: night))
                    .padding(8)
            }
            VStack {
                HStack {
                    Text("成熟预览").font(.caption)
                    Spacer()
                    Button { night.toggle() } label: {
                        Image(systemName: night ? "moon.stars.fill" : "sun.max.fill").frame(width: 24, height: 24)
                    }.buttonStyle(.plain).help(night ? "预览白天" : "预览夜晚")
                }
                Spacer()
            }.padding(10).foregroundStyle(night ? Color.white.opacity(0.85) : Color.black.opacity(0.65))
        }
    }

    private var appearances: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("外观").font(.headline)
                Spacer()
                Text("养成 \(count) 次").foregroundStyle(.secondary).font(.caption)
            }
            ForEach(PlantVariant.allCases) { style in
                let locked = !available(style)
                Button { variant = style } label: {
                    HStack(spacing: 8) {
                        Group {
                            if style == .mutation && locked {
                                Image(systemName: "sparkles").font(.title2).foregroundStyle(.secondary)
                            } else {
                                PlantCanvas(drawing: BotanicalDrawing(species, progress: 1, planter: pot, variant: style))
                            }
                        }
                            .frame(width: 46, height: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(style == .mutation && locked ? "隐藏变异" : style.name(for: species)).fontWeight(.medium)
                            if style == .mutation {
                                Text(locked ? "养成随机发现 · 6 次保底" : "稀有变异").font(.caption).foregroundStyle(.secondary)
                            } else if style != .original {
                                Text("第 \(style.requiredMaturities) 次养成").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if locked { Image(systemName: "lock").font(.caption) }
                        else if style == variant { Image(systemName: "checkmark").foregroundStyle(accent) }
                    }
                    .padding(.horizontal, 8).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 8).fill(accent.opacity(variant == style ? 0.14 : 0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(accent.opacity(variant == style ? 0.56 : 0.1)))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(style == variant ? .isSelected : [])
            }
        }.frame(width: 186)
    }
}
