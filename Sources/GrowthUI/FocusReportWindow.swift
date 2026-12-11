import AppKit
import Combine
import GrowthCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class FocusReportWindow: NSObject, NSWindowDelegate, ObservableObject {
    private let model: GardenModel
    private var archive: FocusReportArchive?
    private var archivedSessions = [Session]()
    private var observation: AnyCancellable?
    private var anchor = Date()
    private var followsToday = true
    private(set) var window: NSWindow?
    @Published private(set) var report: FocusReport?
    private(set) var period: ReportPeriod = .week

    init(model: GardenModel) { self.model = model }

    func show() { show(date: Date()) }

    func show(date: Date) {
        anchor = min(Date(), date)
        followsToday = FocusDates.local.isDateInToday(anchor)
        refresh(model.garden)
        if window == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 660),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                 backing: .buffered, defer: false)
            panel.title = "专注报告"
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView: ReportBrowser(controller: self))
            panel.contentMinSize = NSSize(width: 634, height: 420)
            panel.center()
            panel.setFrameAutosaveName("GrowthFocusReport")
            panel.delegate = self
            window = panel
            observation = model.$clock.dropFirst()
                .throttle(for: .seconds(1), scheduler: RunLoop.main, latest: true)
                .sink { [weak self] clock in self?.refresh(clock.garden) }
        }
        NSApp.activate()
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func choose(_ period: ReportPeriod) {
        self.period = period
        refresh(model.garden)
    }

    func move(by distance: Int) {
        let unit: Calendar.Component = period == .week ? .weekOfYear : .month
        guard let target = FocusDates.local.date(byAdding: unit, value: distance, to: anchor) else { return }
        let now = Date()
        followsToday = period.interval(containing: target).end > now
        anchor = followsToday ? now : target
        refresh(model.garden)
    }

    func refreshPeriod() {
        archive = nil
        refresh(model.garden)
    }

    private func refresh(_ garden: Garden) {
        if followsToday { anchor = Date() }
        if archive == nil || archivedSessions != garden.history {
            archivedSessions = garden.history
            archive = FocusReportArchive(sessions: archivedSessions)
        }
        report = FocusReport(garden: garden, period: period, date: anchor, archive: archive)
    }

    func close() { window?.close() }

    func windowWillClose(_ notification: Notification) {
        observation = nil
        window = nil
        report = nil
        archive = nil
        archivedSessions = []
    }

    func save() {
        guard let window, window.attachedSheet == nil, let snapshot = report else { return }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "生长-专注" + snapshot.period.title + "-" + (snapshot.days.first?.key ?? "") + ".png"
        panel.beginSheetModal(for: window) { [weak self, weak window, weak panel] response in
            guard response == .OK, let window, self?.window === window, let url = panel?.url else { return }
            do {
                try FocusReportPoster(report: snapshot).exportPNG(to: url)
            } catch {
                let alert = NSAlert()
                alert.messageText = "无法导出专注报告"
                alert.informativeText = error.localizedDescription
                alert.beginSheetModal(for: window, completionHandler: nil)
            }
        }
    }
}

private struct ReportBrowser: View {
    @ObservedObject var controller: FocusReportWindow

    var body: some View {
        VStack(spacing: 0) {
            if let report = controller.report {
                HStack {
                    Picker("周期", selection: Binding(get: { controller.period }, set: controller.choose)) {
                        ForEach(ReportPeriod.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 132)
                    Spacer()
                    Button { controller.move(by: -1) } label: { Image(systemName: "chevron.left") }
                        .accessibilityLabel(report.period == .week ? "上周" : "上个月")
                    Button(report.period == .week ? "本周" : "本月") { controller.show() }
                    Button { controller.move(by: 1) } label: { Image(systemName: "chevron.right") }
                        .disabled(report.interval.end > Date())
                        .accessibilityLabel(report.period == .week ? "下周" : "下个月")
                    Spacer()
                    Button { controller.save() } label: { Label("导出 PNG…", systemImage: "square.and.arrow.up") }
                }.padding(.horizontal, 20).padding(.vertical, 12)
                Divider()
                ScrollView {
                    FocusReportPoster(report: report).padding(.vertical, 16).frame(maxWidth: .infinity)
                }
                .background(Color(nsColor: .underPageBackgroundColor))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in controller.refreshPeriod() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in controller.refreshPeriod() }
    }
}
