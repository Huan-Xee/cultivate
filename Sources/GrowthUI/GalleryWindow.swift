import AppKit
import Combine
import GrowthCore
import SwiftUI

@MainActor
final class GalleryWindow: NSObject, NSWindowDelegate {
    private let model: GardenModel
    private(set) var window: NSWindow?

    init(model: GardenModel) {
        self.model = model
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 596),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "奇遇图鉴"
            window.contentMinSize = NSSize(width: 650, height: 485)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: GalleryView(model: model))
            window.center()
            window.setFrameAutosaveName("GrowthDiscoveries")
            window.delegate = self
            self.window = window
        }
        NSApp.activate()
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }
    func windowWillClose(_ notification: Notification) { window = nil }
}

private enum AlbumPage: String, CaseIterable {
    case visitors = "访客"
    case secrets = "彩蛋"
    case medals = "勋章"
    case mutations = "变异"
}

private struct DiscoveryAlbum: Equatable {
    let visitors: [GardenVisitor: Date]
    let secrets: [GardenSecret: Date]
    let mutations: Set<Species>
    let mutationDates: [Species: Date]
    let counts: [Species: Int]
    let achievements: Set<GardenMedal>
    let percentages: [GardenMedal: Int]

    init(_ clock: GardenClock) {
        let garden = clock.garden
        visitors = Dictionary(uniqueKeysWithValues: GardenVisitor.allCases.compactMap { visitor in
            garden.date(for: visitor).map { (visitor, $0) }
        })
        secrets = Dictionary(uniqueKeysWithValues: GardenSecret.allCases.compactMap { secret in
            garden.date(for: secret).map { (secret, $0) }
        })
        mutations = Set(Species.allCases.filter { garden.canUse(.mutation, for: $0) })
        mutationDates = Dictionary(uniqueKeysWithValues: mutations.compactMap { species in
            garden.mutationDate(for: species).map { (species, $0) }
        })
        counts = Dictionary(uniqueKeysWithValues: Species.allCases.map { ($0, garden.growthCount(for: $0)) })
        let medals = MedalProgress(clock)
        achievements = medals.earned
        percentages = medals.fractions.mapValues { Int(($0 * 100).rounded(.down)) }
    }

    func tally(_ tab: AlbumPage) -> String {
        switch tab {
        case .visitors: return "\(visitors.count) / \(GardenVisitor.allCases.count)"
        case .secrets: return "\(secrets.count) / \(GardenSecret.allCases.count)"
        case .medals: return "\(achievements.count) / \(GardenMedal.allCases.count)"
        case .mutations: return "\(mutations.count) / \(Species.allCases.count)"
        }
    }
}

private extension GardenVisitor {
    var clueTitle: String {
        switch self {
        case .butterfly: return "蓝色翅影"
        case .bee: return "花间来客"
        case .ladybug: return "盆沿的红点"
        case .bird: return "枝头歌声"
        case .cat: return "神秘爪印"
        }
    }

    var clue: String {
        switch self {
        case .butterfly: return "一双蓝色的翅膀，喜欢在花丛间打转。"
        case .bee: return "闻着花香赶来的小小采蜜工。"
        case .ladybug: return "一粒会沿着盆沿走动的红色纽扣。"
        case .bird: return "枝头的歌手偶尔会来盆边歇脚。"
        case .cat: return "花盆旁有一串小爪印，还落下了几根橘色的毛。"
        }
    }
}

private extension GardenSecret {
    var clueTitle: String {
        switch self {
        case .satellite: return "高空信号"
        case .petals: return "春日车票"
        case .constellation: return "花心的星图"
        case .chimes: return "清脆回响"
        case .honey: return "金色甜香"
        case .lanterns: return "枝叶微光"
        }
    }
}

private struct GalleryView: View {
    @State private var album: DiscoveryAlbum
    @State private var page = AlbumPage.visitors
    @State private var visitor: GardenVisitor
    @State private var secret: GardenSecret
    @State private var species: Species
    @State private var replayID = UUID()
    @Environment(\.colorScheme) private var scheme
    private let updates: AnyPublisher<DiscoveryAlbum, Never>

    @MainActor init(model: GardenModel) {
        let initial = DiscoveryAlbum(model.clock)
        _album = State(initialValue: initial)
        _visitor = State(initialValue: GardenVisitor.allCases.first { initial.visitors[$0] != nil } ?? .butterfly)
        _secret = State(initialValue: GardenSecret.allCases.first { initial.secrets[$0] != nil } ?? .satellite)
        _species = State(initialValue: Species.allCases.first { initial.mutations.contains($0) } ?? .pothos)
        // Sessions publish at 10 Hz. Only inspect history once a second while the window is open.
        updates = model.$clock.throttle(for: .seconds(1), scheduler: RunLoop.main, latest: true)
            .map(DiscoveryAlbum.init).removeDuplicates().eraseToAnyPublisher()
    }

    private var accent: Color {
        scheme == .dark ? Color(red: 0.58, green: 0.83, blue: 0.71) : Color(red: 0.20, green: 0.41, blue: 0.34)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(AlbumPage.allCases, id: \.self) { tab in
                    Button {
                        page = tab
                        replayID = UUID()
                    } label: {
                        HStack(spacing: 10) {
                            Text(tab.rawValue).font(.headline)
                            Text(album.tally(tab)).font(.callout).monospacedDigit()
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .foregroundStyle(tab == page ? Color.white : .primary)
                        .background(RoundedRectangle(cornerRadius: 9)
                            .fill(tab == page ? Color(red: 0.21, green: 0.43, blue: 0.36) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == page ? .isSelected : [])
                }
            }.padding(12).background(.bar)
            Divider()
            if page == .medals {
                medalGrid
            } else {
                HStack(spacing: 0) {
                    catalogue.frame(width: 254)
                    Divider()
                    ScrollView {
                        VStack(spacing: 14) {
                            detail
                        }
                        .frame(maxWidth: 480).padding(22).frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .tint(accent)
        .onReceive(updates) { album = $0 }
    }

    private var catalogue: some View {
        ScrollView {
            VStack(spacing: 5) {
                switch page {
                case .visitors:
                    ForEach(GardenVisitor.allCases) { item in
                        let date = album.visitors[item]
                        row(date == nil ? item.clueTitle : item.name, subheading: dateLabel(date), selected: visitor == item) {
                            if date != nil { VisitorIcon(visitor: item) } else { mystery }
                        } choose: { visitor = item }
                    }
                case .secrets:
                    ForEach(GardenSecret.allCases) { item in
                        let date = album.secrets[item]
                        row(date == nil ? item.clueTitle : item.name, subheading: dateLabel(date), selected: secret == item) {
                            if date != nil { SecretIcon(secret: item) } else { mystery }
                        } choose: { secret = item }
                    }
                case .mutations:
                    ForEach(Species.allCases) { item in
                        let found = album.mutations.contains(item)
                        let count = album.counts[item, default: 0]
                        let status = found ? item.mutationName : "保底进度  \(count) / \(PlantVariant.mutation.requiredMaturities)"
                        row(item.name, subheading: status, selected: species == item) {
                            if found {
                                PlantCanvas(drawing: BotanicalDrawing(item, progress: 1, variant: .mutation))
                            } else { mystery }
                        } choose: { species = item }
                    }
                case .medals: EmptyView()
                }
            }.padding(12)
        }
        .background(.bar)
    }

    private func dateLabel(_ date: Date?) -> String {
        date?.formatted(.dateTime.year().month().day()) ?? "查看线索"
    }

    private var mystery: some View {
        Image(systemName: "questionmark.diamond").font(.title2).foregroundStyle(.secondary)
    }

    private func row<Icon: View>(_ title: String, subheading: String, selected: Bool,
                                 @ViewBuilder icon: () -> Icon, choose: @escaping () -> Void) -> some View {
        Button {
            choose()
            replayID = UUID()
        } label: {
            HStack(spacing: 13) {
                icon().frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.headline)
                    Text(subheading).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.padding(9).contentShape(Rectangle())
                .background(RoundedRectangle(cornerRadius: 9).fill(accent.opacity(selected ? 0.15 : 0)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var detail: some View {
        switch page {
        case .visitors:
            if let date = album.visitors[visitor] {
                stage(.pothos, .original, .terracotta, visitor: visitor)
                heading(visitor.name)
                Text("初次见面  " + dateLabel(date)).foregroundStyle(.secondary)
                replay
            } else {
                clue(visitor.clue, caption: "植物摆在桌面时，偶尔会有小客人来访。")
            }
        case .secrets:
            if let date = album.secrets[secret] {
                stage(secret.species, secret.variant, secret.planter, secret: secret)
                heading(secret.name)
                Text([secret.species.name, secret.variant.name(for: secret.species), secret.planter.name]
                    .joined(separator: "  ·  "))
                Text("首次发现  " + dateLabel(date)).foregroundStyle(.secondary)
                replay
            } else {
                clue(secret.hint, caption: "在收藏柜搭配成熟收藏、外观和花盆，再摆到桌面。")
            }
        case .mutations:
            if album.mutations.contains(species) {
                stage(species, .mutation, .terracotta)
                heading(species.mutationName)
                Text(species.name + "  ·  已养成 \(album.counts[species, default: 0]) 次")
                if let date = album.mutationDates[species] {
                    Text("首次发现  " + dateLabel(date)).foregroundStyle(.secondary)
                }
            } else {
                let goal = PlantVariant.mutation.requiredMaturities
                let count = album.counts[species, default: 0]
                clue(species.name + "的隐藏变异", caption: "每次养成有 1/8 的机会发现，第 \(goal) 次必得。")
                ProgressView(value: Double(count), total: Double(goal)).frame(maxWidth: 260)
                Text("已养成 \(count) 次，距保底还有 \(max(0, goal - count)) 次").font(.callout).foregroundStyle(.secondary)
            }
        case .medals: EmptyView()
        }
    }

    private func stage(_ species: Species, _ variant: PlantVariant, _ planter: Planter,
                       visitor: GardenVisitor? = nil, secret: GardenSecret? = nil) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(accent.opacity(0.075))
            PlantCanvas(drawing: BotanicalDrawing(species, progress: 1, planter: planter, variant: variant))
                .overlay {
                    GardenEffectView(visitor: visitor, secret: secret, planter: nil, progress: 1).id(replayID)
                }
                .padding(16)
        }.frame(height: 298)
    }

    private func heading(_ name: String) -> some View {
        Text(name).font(.system(size: 23, weight: .medium, design: .serif))
    }

    private var replay: some View {
        Button { replayID = UUID() } label: {
            Label("再看一次", systemImage: "arrow.counterclockwise")
        }.controlSize(.large)
    }

    private func clue(_ text: String, caption: String) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.fill").font(.system(size: 32)).foregroundStyle(accent)
                .frame(width: 88, height: 88).background(accent.opacity(0.10), in: Circle())
            Text(text).font(.title3.weight(.medium)).multilineTextAlignment(.center)
            Text(caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.frame(minHeight: 275)
    }

    private var medalGrid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(GardenMedal.allCases) { medal in
                    let earned = album.achievements.contains(medal)
                    let percent = album.percentages[medal, default: 0]
                    HStack(spacing: 14) {
                        MedalIcon(medal: medal).frame(width: 58, height: 64)
                            .saturation(earned ? 1 : 0.12).opacity(earned ? 1 : 0.62)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(medal.name).font(.headline)
                                Spacer()
                                Text(earned ? "已获得" : "\(percent)%").font(.caption).monospacedDigit()
                                    .foregroundStyle(earned ? accent : .secondary)
                            }
                            Text(medal.goal).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            ProgressView(value: Double(percent), total: 100).controlSize(.small)
                        }
                    }.padding(.horizontal, 13).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(accent.opacity(earned ? 0.09 : 0.035)))
                }
            }.padding(16)
        }
    }
}
