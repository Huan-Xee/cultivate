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

@MainActor
final class ProgressDisplayPreferences: ObservableObject {
    private let defaults: UserDefaults
    private enum Key {
        static let showBar = "showGrowthProgressBar"
        static let showPercent = "showGrowthPercentage"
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
