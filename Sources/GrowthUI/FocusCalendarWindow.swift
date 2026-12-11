import AppKit
import Combine
import GrowthCore
import SwiftUI

@MainActor
final class FocusCalendarWindowController: NSObject, NSWindowDelegate {
    private let model: GardenModel
    private let report: FocusReportWindow
    private(set) var window: NSWindow?

    init(model: GardenModel, report: FocusReportWindow? = nil) {
        self.model = model
        self.report = report ?? FocusReportWindow(model: model)
    }

    func show() {
        if window == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 650),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                 backing: .buffered, defer: false)
            panel.title = "专注日历"
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView: FocusCalendarView(data: FocusCalendarData(model),
                                                                        openReport: report.show(date:)))
            panel.contentMinSize = NSSize(width: 490, height: 540)
            panel.center()
            panel.setFrameAutosaveName("GrowthFocusCalendar")
            panel.delegate = self
            window = panel
        }
        NSApp.activate()
        window?.deminiaturize(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }
    func windowWillClose(_ notification: Notification) { window = nil }
}

@MainActor
final class FocusCalendarData: ObservableObject {
    @Published private var completed = FocusHistory()
    @Published private var active = FocusHistory()

    init(_ model: GardenModel) {
        // History shares its array storage between ticks. Only regroup it on completion or import.
        model.$clock.map(\.garden.history)
            .removeDuplicates()
            .map { FocusHistory($0) }
            .assign(to: &$completed)
        // A paused or completed session must update synchronously with the archive.
        // During focus only the displayed second, first fraction and day boundaries matter.
        model.$clock.map { (session: $0.garden.active, running: $0.running) }
            .removeDuplicates { old, new in
                guard old.running, new.running, let a = old.session, let b = new.session else {
                    return old.session == new.session
                }
                return a.id == b.id && a.elapsed.rounded(.down) == b.elapsed.rounded(.down)
                    && a.dailyFocus?.count == b.dailyFocus?.count
            }
            .map { FocusHistory($0.session.map { [$0] } ?? []) }
            .assign(to: &$active)
    }

    func day(_ key: String) -> FocusDay {
        var result = completed.days[key] ?? FocusDay()
        if let live = active.days[key] { result.merge(live) }
        return result
    }
}

private struct CalendarCell: Identifiable {
    let date: Date
    let day: Int
    let focus: FocusDay
    var id: Date { date }
}

private func durationText(_ seconds: TimeInterval) -> String {
    seconds > 0 && seconds < 1 ? "不足 1 秒" : clockText(seconds)
}

private struct FocusCalendarView: View {
    @ObservedObject var data: FocusCalendarData
    let openReport: (Date) -> Void
    @State private var selected = Date()
    @State private var today = Date()
    @Environment(\.colorScheme) private var scheme
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)
    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

    private var tint: Color {
        scheme == .dark ? Color(red: 0.6, green: 0.84, blue: 0.68) : Color(red: 0.17, green: 0.39, blue: 0.28)
    }

    var body: some View {
        let calendar = FocusDates.local
        let first = calendar.dateInterval(of: .month, for: selected)?.start ?? selected
        let count = calendar.range(of: .day, in: .month, for: selected)?.count ?? 0
        let offset = (calendar.component(.weekday, from: first) + 5) % 7
        let cells = (0..<count).compactMap { index -> CalendarCell? in
            guard let date = calendar.date(byAdding: .day, value: index, to: first) else { return nil }
            return CalendarCell(date: date, day: index + 1,
                                focus: data.day(FocusDates.key(for: date, calendar: calendar)))
        }
        VStack(alignment: .leading, spacing: 12) {
            monthHeader(calendar: calendar, cells: cells)
            LazyVGrid(columns: columns) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day).font(.callout).foregroundStyle(.secondary)
                }
            }
            GeometryReader { proxy in
                let rows = max(1, (offset + cells.count + 6) / 7)
                let height = floor((proxy.size.height - 5 * CGFloat(rows - 1)) / CGFloat(rows))
                LazyVGrid(columns: columns, spacing: 5) {
                    ForEach(0..<offset, id: \.self) { _ in Color.clear.frame(height: height) }
                    ForEach(cells) { cell in
                        dateButton(cell, height: height, calendar: calendar)
                    }
                }
            }
            HStack(spacing: 4) {
                ForEach(FocusPlant.stages.indices, id: \.self) { index in
                    if index > 0 { Spacer(minLength: 0) }
                    FocusPlant(stage: index).frame(width: 22, height: 22)
                    Text(FocusPlant.stages[index].label).font(.caption).foregroundStyle(.secondary)
                }
            }.accessibilityLabel("每日专注越久，植株越繁茂。满两小时盛开。")
            Divider()
            detail(data.day(FocusDates.key(for: selected, calendar: calendar)), calendar: calendar)
        }
        .padding(18)
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refreshDay() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshDay() }
    }

    private func refreshDay() {
        let now = Date()
        if FocusDates.local.isDate(today, inSameDayAs: selected) { selected = now }
        today = now
    }

    private func monthHeader(calendar: Calendar, cells: [CalendarCell]) -> some View {
        let year = calendar.component(.year, from: selected)
        let month = calendar.component(.month, from: selected)
        let days = cells.filter { $0.focus.seconds > 0 }.count
        let duration = cells.reduce(0.0) { $0 + $1.focus.seconds }
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("\(String(year)) 年 \(month) 月").font(.system(size: 23, weight: .medium, design: .serif))
                Spacer()
                Button("专注报告…") { openReport(selected) }
                Button { moveMonth(-1, calendar: calendar) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("上个月")
                Button("今天") { selected = Date(); today = selected }
                Button { moveMonth(1, calendar: calendar) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("下个月")
                    .disabled(calendar.isDate(selected, equalTo: today, toGranularity: .month))
            }
            Text("本月专注 \(durationText(duration))　·　共 \(days) 天")
                .monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func moveMonth(_ amount: Int, calendar: Calendar) {
        guard let date = calendar.date(byAdding: .month, value: amount, to: selected) else { return }
        selected = min(date, today)
    }

    private func dateButton(_ cell: CalendarCell, height: CGFloat, calendar: Calendar) -> some View {
        let chosen = calendar.isDate(cell.date, inSameDayAs: selected)
        let current = calendar.isDate(cell.date, inSameDayAs: today)
        let stage = FocusPlant.stage(for: cell.focus.seconds)
        let status = cell.focus.seconds > 0 ? "专注 " + durationText(cell.focus.seconds) : "暂无专注记录"
        let label = "\(calendar.component(.month, from: cell.date)) 月 \(cell.day) 日，" + status
        return Button { selected = cell.date } label: {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(tint.opacity(stage.map { 0.06 + 0.04 * Double($0) } ?? 0.035))
                if let stage {
                    let size = min(48, max(20, height - 14))
                    FocusPlant(stage: stage)
                        .frame(width: size, height: size)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 3)
                }
                HStack(spacing: 4) {
                    Text(String(cell.day)).monospacedDigit().font(.callout)
                    if current { Circle().fill(tint).frame(width: 5, height: 5) }
                }.padding(.leading, 7).padding(.top, 4)
            }
            .frame(height: height)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(chosen ? tint : .clear, lineWidth: 1.75))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(cell.date > today)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func detail(_ focus: FocusDay, calendar: Calendar) -> some View {
        let month = calendar.component(.month, from: selected)
        let day = calendar.component(.day, from: selected)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(month) 月 \(day) 日").font(.headline)
                Spacer()
                Text(durationText(focus.seconds)).font(.system(size: 19, weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(tint)
            }
            if focus.byPlant.isEmpty {
                Text("这一天还没有专注记录").foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(spacing: 15) {
                        ForEach(Species.allCases) { plant in
                            if let seconds = focus.byPlant[plant] {
                                Text(plant.name + "  " + durationText(seconds)).monospacedDigit()
                            }
                        }
                    }.padding(.bottom, 4)
                }
            }
            if focus.includesLegacyFocus {
                Text("含旧版记录，旧版时长按会话开始日汇总。").font(.caption).foregroundStyle(.secondary)
            }
        }.frame(height: 80, alignment: .topLeading)
    }
}
