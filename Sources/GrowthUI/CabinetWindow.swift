import AppKit
import Combine
import GrowthCore
import SwiftUI

@MainActor
final class CabinetWindowController: NSObject, NSWindowDelegate {
    private(set) var window: NSWindow?
    private let model: GardenModel
    private let showCard: (Species) -> Void
    var onPlace: (() -> Void)?

    init(model: GardenModel, showCard: @escaping (Species) -> Void) {
        self.model = model
        self.showCard = showCard
    }

    func show() {
        if window == nil {
            let cabinet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 600),
                                   styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                   backing: .buffered, defer: false)
            cabinet.title = "收藏柜"
            cabinet.contentMinSize = NSSize(width: 600, height: 490)
            cabinet.isReleasedWhenClosed = false
            cabinet.contentView = NSHostingView(rootView: CabinetView(model: model, showCard: showCard) { [weak self] plant, pot in
                guard let self, self.model.place(plant, in: pot) else { return }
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
}

// A running session publishes ten ticks per second. Redraw the cabinet only when its inventory changes.
private struct CabinetInventory: Equatable {
    let selected: Species
    let planter: Planter
    let unlocked: Set<Species>
    let collection: Set<Species>
    let pots: Set<Planter>
    let activePlant: Species?

    init(_ clock: GardenClock) {
        let garden = clock.garden
        selected = garden.selected
        planter = garden.planter
        unlocked = garden.unlocked
        collection = garden.collection
        pots = Set(Planter.allCases.filter(clock.canUse))
        activePlant = garden.active?.plant
    }
}

private struct CabinetView: View {
    let model: GardenModel
    let showCard: (Species) -> Void
    let place: (Species, Planter) -> Void
    @State private var inventory: CabinetInventory
    @State private var species: Species
    @State private var pot: Planter
    @State private var storageMessage: String?
    @Environment(\.colorScheme) private var scheme
    private static let pots = Dictionary(uniqueKeysWithValues: Planter.allCases.map { ($0, BotanicalDrawing(potOnly: $0)) })

    @MainActor init(model: GardenModel, showCard: @escaping (Species) -> Void,
                    place: @escaping (Species, Planter) -> Void) {
        self.model = model
        self.showCard = showCard
        self.place = place
        _inventory = State(initialValue: CabinetInventory(model.clock))
        _species = State(initialValue: model.garden.selected)
        _pot = State(initialValue: model.garden.planter)
    }

    private var accent: Color {
        scheme == .dark ? Color(red: 0.65, green: 0.82, blue: 0.70) : Color(red: 0.20, green: 0.40, blue: 0.30)
    }

    private var restrictions: [String] {
        var result = [String]()
        if !inventory.unlocked.contains(species), let previous = species.predecessor {
            result.append("养成熟" + previous.name + "后解锁" + species.name)
        }
        if !inventory.pots.contains(pot) { result.append("累计专注 \(pot.unlockMinutes) 分钟解锁" + pot.name) }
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
                            Button { species = plant } label: {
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
            }.padding(14).frame(width: 166).background(.bar)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(species.name).font(.system(size: 27, weight: .medium, design: .serif))
                            Spacer()
                            if inventory.collection.contains(species) {
                                Button("查看纪念卡") { showCard(species) }
                            }
                        }
                        ZStack(alignment: .bottomLeading) {
                            RoundedRectangle(cornerRadius: 12).fill(accent.opacity(0.07))
                            PlantCanvas(drawing: BotanicalDrawing(species, progress: 1, planter: pot))
                                .padding(10).frame(maxWidth: .infinity, maxHeight: .infinity)
                            Text("成熟预览").font(.caption).foregroundStyle(.secondary).padding(12)
                        }.frame(height: 228)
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
                        Text("桌面 · " + inventory.selected.name + " / " + inventory.planter.name).font(.callout)
                        ForEach(restrictions, id: \.self) { Text($0).foregroundStyle(.secondary).font(.caption) }
                        if let storageMessage { Text(storageMessage).foregroundStyle(.red).font(.caption) }
                    }
                    Spacer()
                    Button("摆到桌面") { place(species, pot) }
                        .buttonStyle(.borderedProminent).disabled(!restrictions.isEmpty)
                }.padding(14)
            }
        }
        .tint(accent)
        .onReceive(model.$clock.map(CabinetInventory.init).removeDuplicates()) { inventory = $0 }
        .onReceive(model.$storageMessage) { storageMessage = $0 }
    }
}
