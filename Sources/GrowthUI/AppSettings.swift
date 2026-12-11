import AppKit
import SwiftUI

enum DesktopLighting: String, CaseIterable, Identifiable {
    case automatic, day, night
    var id: Self { self }
    var title: String {
        switch self {
        case .automatic: return "随时间"
        case .day: return "白天"
        case .night: return "夜晚"
        }
    }

    func isNight(at date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> Bool {
        switch self {
        case .automatic: return !(6..<19).contains(calendar.component(.hour, from: date))
        case .day: return false
        case .night: return true
        }
    }
}

@MainActor
final class NotificationPreferences: ObservableObject {
    private let defaults: UserDefaults
    private enum Key {
        static let plantMaturity = "notifyPlantMaturity"
        static let plantUnlock = "notifyPlantUnlock"
        static let planterUnlock = "notifyPlanterUnlock"
    }

    @Published var plantMaturity: Bool {
        didSet { defaults.set(plantMaturity, forKey: Key.plantMaturity) }
    }
    @Published var plantUnlock: Bool {
        didSet { defaults.set(plantUnlock, forKey: Key.plantUnlock) }
    }
    @Published var planterUnlock: Bool {
        didSet { defaults.set(planterUnlock, forKey: Key.planterUnlock) }
    }
    var anyEnabled: Bool { plantMaturity || plantUnlock || planterUnlock }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        plantMaturity = defaults.object(forKey: Key.plantMaturity) as? Bool ?? true
        plantUnlock = defaults.object(forKey: Key.plantUnlock) as? Bool ?? true
        planterUnlock = defaults.object(forKey: Key.planterUnlock) as? Bool ?? true
    }
}

enum DesktopInteraction: String, CaseIterable, Identifiable {
    case normal, avoid, passThrough
    var id: Self { self }
    var title: String {
        switch self {
        case .normal: return "正常交互"
        case .avoid: return "智能避让"
        case .passThrough: return "完全穿透"
        }
    }
}

@MainActor
final class ProgressDisplayPreferences: ObservableObject {
    private let defaults: UserDefaults
    private enum Key {
        static let showBar = "showGrowthProgressBar"
        static let showPercent = "showGrowthPercentage"
    }

    @Published var visitors: Bool { didSet { defaults.set(visitors, forKey: "gardenVisitors") } }
    @Published var effects: Bool { didSet { defaults.set(effects, forKey: "gardenEffects") } }
    @Published var locked: Bool { didSet { defaults.set(locked, forKey: "lockDesktopGarden") } }
    @Published var interaction: DesktopInteraction { didSet { defaults.set(interaction.rawValue, forKey: "desktopInteraction") } }
    @Published var shelf: ShelfStyle { didSet { defaults.set(shelf.rawValue, forKey: "gardenShelf") } }
    var shelfOrigin: CGPoint? {
        get { defaults.string(forKey: "gardenShelfOrigin").map(NSPointFromString) }
        set { defaults.set(newValue.map(NSStringFromPoint), forKey: "gardenShelfOrigin") }
    }

    @Published var showBar: Bool {
        didSet { defaults.set(showBar, forKey: Key.showBar) }
    }
    @Published var showPercent: Bool {
        didSet { defaults.set(showPercent, forKey: Key.showPercent) }
    }
    @Published var lighting: DesktopLighting {
        didSet { defaults.set(lighting.rawValue, forKey: "desktopLighting") }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        visitors = defaults.object(forKey: "gardenVisitors") as? Bool ?? true
        effects = defaults.object(forKey: "gardenEffects") as? Bool ?? true
        locked = defaults.bool(forKey: "lockDesktopGarden")
        interaction = defaults.string(forKey: "desktopInteraction").flatMap(DesktopInteraction.init) ?? .normal
        shelf = defaults.string(forKey: "gardenShelf").flatMap(ShelfStyle.init) ?? .none
        showBar = defaults.object(forKey: Key.showBar) as? Bool ?? true
        showPercent = defaults.object(forKey: Key.showPercent) as? Bool ?? true
        lighting = defaults.string(forKey: "desktopLighting").flatMap(DesktopLighting.init(rawValue:)) ?? .automatic
    }
}

@MainActor
final class AppSettingsWindow: NSWindow {
    init(notifications: GardenNotifications, display: ProgressDisplayPreferences, updates: AppUpdates,
         model: GardenModel) {
        let settings = AppSettingsView(display: display, notifications: notifications, preferences: notifications.preferences,
                                       updates: updates, model: model)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 420, height: 650),
                   styleMask: [.titled, .closable], backing: .buffered, defer: true)
        title = "设置"
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: settings)
        center()
    }
}

private struct AppSettingsView: View {
    @ObservedObject var display: ProgressDisplayPreferences
    @ObservedObject var notifications: GardenNotifications
    @ObservedObject var preferences: NotificationPreferences
    @ObservedObject var updates: AppUpdates
    let model: GardenModel

    var body: some View {
        Form {
            Section("桌面显示") {
                Toggle("显示生长进度条", isOn: $display.showBar)
                Toggle("显示成熟百分比", isOn: $display.showPercent)
                // NSSegmentedControl can send its action while Form is updating its rows.
                Picker("昼夜外观", selection: Binding(get: { display.lighting }, set: { choice in
                    DispatchQueue.main.async { display.lighting = choice }
                })) {
                    ForEach(DesktopLighting.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
                if display.lighting == .automatic {
                    Text("当地时间 06:00 切换白天，19:00 切换夜晚。").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("本地存档") {
                HStack {
                    Button("导出备份…") { GardenBackupPanel.export(model) }
                    Button("导入备份…") { GardenBackupPanel.restore(model) }
                }
            }
            Section("桌面花园") {
                Picker("像素置物架", selection: $display.shelf) {
                    ForEach(ShelfStyle.allCases) { Text($0.title).tag($0) }
                }
                if display.shelf != .none {
                    Text("拖动一盆或花架可整体移动。选「自由摆放」可回到原位置。").font(.caption).foregroundStyle(.secondary)
                }
                Toggle("随机访客", isOn: $display.visitors)
                Toggle("生长特效与组合彩蛋", isOn: $display.effects)
                Toggle("锁定位置", isOn: $display.locked)
                Picker("鼠标交互", selection: $display.interaction) {
                    ForEach(DesktopInteraction.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented)
                Text("智能避让会在指针停留后淡出并穿透，移开即恢复。完全穿透时可从菜单栏恢复交互。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("通知提醒") {
                Toggle("植物成熟", isOn: binding(for: \.plantMaturity))
                Toggle("新植物解锁", isOn: binding(for: \.plantUnlock))
                Toggle("新花盆解锁", isOn: binding(for: \.planterUnlock))
            }
            Section("macOS 通知权限") {
                switch notifications.permission {
                case .unknown:
                    Text("正在读取权限…").foregroundStyle(.secondary)
                case .notDetermined:
                    Button("允许系统通知…", action: notifications.requestPermissionIfNeeded)
                        .disabled(!preferences.anyEnabled)
                case .allowed:
                    LabeledContent {
                        Button("打开系统设置…", action: notifications.openSystemSettings)
                    } label: {
                        Label("已允许系统通知", systemImage: "checkmark.circle")
                    }
                case .denied:
                    LabeledContent("系统通知已关闭") {
                        Button("打开系统设置…", action: notifications.openSystemSettings)
                    }
                case .unavailable:
                    Text("当前无法使用系统通知。").foregroundStyle(.secondary)
                }
            }
            Section("软件更新") {
                Toggle("自动检查更新", isOn: Binding(get: { updates.automaticallyChecks },
                                               set: updates.setAutomaticallyChecks))
                    .disabled(!updates.isAvailable)
                LabeledContent("当前版本 " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")) {
                    if updates.isAvailable {
                        Button(updates.isChecking ? "正在检查…" : "检查更新…", action: updates.checkManually)
                            .disabled(updates.isChecking)
                    } else {
                        Text("仅正式版可更新").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            notifications.refreshPermission()
        }
    }

    private func binding(for key: ReferenceWritableKeyPath<NotificationPreferences, Bool>) -> Binding<Bool> {
        Binding {
            preferences[keyPath: key]
        } set: { enabled in
            preferences[keyPath: key] = enabled
            if enabled, case .notDetermined = notifications.permission {
                notifications.requestPermissionIfNeeded()
            }
        }
    }
}
