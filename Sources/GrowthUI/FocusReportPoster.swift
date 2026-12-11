import AppKit
import GrowthCore
import SwiftUI

private enum ReportInk {
    static let paper = Color(red: 1.0, green: 0.979, blue: 0.914)
    static let pine = Color(red: 0.12, green: 0.25, blue: 0.22)
    static let sage = Color(red: 0.32, green: 0.42, blue: 0.36)
    static let coral = Color(red: 0.85, green: 0.37, blue: 0.23)
    static let line = Color(red: 0.80, green: 0.82, blue: 0.70)
}

private func reportTime(_ seconds: TimeInterval) -> String {
    if seconds > 0 && seconds < 1 { return "不足 1 秒" }
    return (seconds < 3_600 ? "00:" : "") + clockText(seconds)
}

/// The browser and local PNG use the same poster, with dynamic height for long collections.
struct FocusReportPoster: View {
    let report: FocusReport

    @MainActor
    func exportPNG(to url: URL) throws {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 2
        guard let cgImage = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url, options: .atomic)
    }

    var body: some View {
        VStack(spacing: 0) {
            hero
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text("每日专注").font(.headline)
                    Spacer()
                    let previous = report.period == .week ? "上周" : "上月"
                    Text(previous + "共 " + reportTime(report.previousSeconds))
                        .font(.callout.monospacedDigit()).foregroundStyle(ReportInk.sage)
                }
                FocusTrend(report: report)
                rule
                highlights
                rule
                discoveries
                if report.includesLegacyFocus {
                    Text("旧版记录按会话开始日归集。").font(.caption).foregroundStyle(ReportInk.sage)
                }
            }.padding(.horizontal, 28).padding(.vertical, 20)
            Rectangle().fill(ReportInk.pine).frame(height: 5)
        }
        .frame(width: 600)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(ReportInk.pine)
        .background(ReportInk.paper)
        .environment(\.colorScheme, .light)
    }

    private var periodLabel: String {
        guard let first = report.days.first, let last = report.days.last else { return "" }
        if report.period == .month { return String(first.key.prefix(7)).replacingOccurrences(of: "-", with: ".") }
        let end = first.key.prefix(4) == last.key.prefix(4) ? String(last.key.suffix(5)) : last.key
        return (first.key + "  –  " + end).replacingOccurrences(of: "-", with: ".")
    }

    private var hero: some View {
        ZStack(alignment: .leading) {
            PlantCanvas(drawing: Self.landscape, viewport: CGRect(x: 0, y: 0, width: 150, height: 46))
            VStack(alignment: .leading, spacing: 9) {
                Text("生长 · 专注" + report.period.title).font(.system(size: 21, weight: .bold, design: .rounded))
                Text(periodLabel).font(.system(size: 14, weight: .medium, design: .monospaced))
                Text(reportTime(report.seconds)).monospacedDigit()
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                Text("累计专注 · \(report.activeDays) 天有记录").font(.callout.weight(.medium))
            }.padding(.leading, 28).padding(.bottom, 12)
            if let favorite = report.favorite {
                PlantCanvas(drawing: BotanicalDrawing(favorite, progress: 1))
                    .frame(width: 158, height: 174)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 48).padding(.top, 7)
            }
        }.frame(height: 184).clipped()
    }

    private var rule: some View {
        Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .foregroundStyle(ReportInk.line).frame(height: 1)
    }

    private var highlights: some View {
        HStack(spacing: 20) {
            let favorite = report.favorite
            let peak = report.bestDay
            metric("最常培养", value: favorite?.name, seconds: report.favoriteSeconds, icon: Self.heart)
            Rectangle().fill(ReportInk.line).frame(width: 1, height: 46)
            metric("最专注的一天", value: peak.map { String($0.key.suffix(5)).replacingOccurrences(of: "-", with: ".") },
                   seconds: peak?.seconds ?? 0, icon: Self.medal)
        }
    }

    private func metric(_ label: String, value: String?, seconds: TimeInterval, icon: BotanicalDrawing) -> some View {
        HStack(spacing: 14) {
            PlantCanvas(drawing: icon, viewport: CGRect(x: 0, y: 0, width: 13, height: 13))
                .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.caption).foregroundStyle(ReportInk.sage)
                Text(value ?? "暂无记录").font(.system(size: 18, weight: .semibold, design: .rounded))
                Text(value == nil ? "—" : reportTime(seconds)).monospacedDigit().font(.callout)
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity)
    }

    private var discoveries: some View {
        let items = report.discoveries
        return VStack(alignment: .leading, spacing: 8) {
            Text("新解锁的收藏 · \(items.count)").font(.headline)
            if items.count == 0 {
                Text("本期没有新的解锁记录").foregroundStyle(ReportInk.sage)
            } else {
                discovery("养成", names: items.plants.map(\.name))
                discovery("花盆", names: items.pots.map(\.name))
                discovery("访客", names: items.visitors.map(\.name))
                discovery("彩蛋", names: items.secrets.map(\.name))
                discovery("变异", names: items.mutations.map { $0.name + " · " + $0.mutationName })
            }
        }
    }

    @ViewBuilder
    private func discovery(_ label: String, names: [String]) -> some View {
        if !names.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(label).foregroundStyle(ReportInk.sage).font(.callout.weight(.medium))
                Text(names.joined(separator: "、")).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct FocusTrend: View {
    let report: FocusReport

    var body: some View {
        let peak = report.bestDay?.seconds ?? 0
        let count = report.days.count
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .trailing) {
                Text(reportTime(peak))
                Spacer()
                Text(peak > 1 ? reportTime(peak / 2) : "")
                Spacer()
                Text("0")
            }.frame(height: 90).font(.caption.monospacedDigit()).foregroundStyle(ReportInk.sage)
            ZStack {
                VStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { index in
                        if index > 0 { Spacer() }
                        Rectangle().fill(ReportInk.line).frame(height: 1)
                    }
                }.frame(height: 80).padding(.bottom, 18)
                HStack(spacing: 0) {
                    ForEach(Array(report.days.enumerated()), id: \.element.id) { index, day in
                        let selected = day.id == report.bestDay?.id
                        VStack(spacing: 6) {
                            ZStack(alignment: .bottom) {
                                Color.clear
                                if day.seconds > 0 && peak > 0 {
                                    let height = max(4, (day.seconds / peak * 20).rounded() * 4)
                                    Rectangle().fill(selected ? ReportInk.coral : Color(red: 0.29, green: 0.57, blue: 0.40))
                                        .overlay(alignment: .top) { Color.white.opacity(0.28).frame(height: 3) }
                                        .frame(height: height)
                                        .padding(.horizontal, count == 7 ? 14 : 2)
                                }
                            }.frame(height: 80)
                            Text(dayLabel(index, count)).font(.caption.monospacedDigit())
                                .foregroundStyle(ReportInk.sage).lineLimit(1).frame(height: 13)
                        }.frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .help(day.key + "  " + reportTime(day.seconds))
                        .accessibilityLabel(day.key + "，专注 " + reportTime(day.seconds))
                    }
                }
                if peak == 0 {
                    Text("本期还没有专注记录").foregroundStyle(ReportInk.sage)
                        .padding(.horizontal, 12).background(ReportInk.paper).padding(.bottom, 18)
                }
            }.padding(.top, 5)
        }
    }

    private func dayLabel(_ index: Int, _ count: Int) -> String {
        if count == 7 { return ["周一", "周二", "周三", "周四", "周五", "周六", "周日"][index] }
        let day = index + 1
        return day == 1 || day == count || (day.isMultiple(of: 5) && day + 2 < count) ? String(day) : ""
    }
}

private extension FocusReportPoster {
    static let heart = BotanicalDrawing { icon in
        let art = PixelStamp(["..111...111..", ".12221.12221.", "1233221222221", "1232222222221",
                              "1222222222221", ".12222222221.", "..122222221..", "...1222221...",
                              "....12221....", ".....121.....", "......1......"])
        icon.stamp(art, at: pt(0, 1), cell: CGSize(width: 1, height: 1), anchor: .zero,
                   palette: [0x934642, 0xED8064, 0xFFD6A3])
    }

    static let medal = BotanicalDrawing { icon in
        let art = PixelStamp(["..111...111..", "..1211.1121..", "...1211121...", "...1122211...",
                              "....33333....", "...3444443...", "..345454443..", "..344555443..",
                              "..345555543..", "..344555443..", "..345444543..", "...3444443...", "....33333...."])
        icon.stamp(art, at: pt(0, 0), cell: CGSize(width: 1, height: 1), anchor: .zero,
                   palette: [0x32695C, 0x82BF88, 0xA36835, 0xF4B54D, 0xFFEC9C])
    }

    static let landscape = BotanicalDrawing { scene in
        scene.blocks([(0, 0, 150, 46)], 0xD1E9DB)
        scene.blocks([(0, 16, 150, 11)], 0xDDEED9)
        scene.blocks([(0, 27, 150, 19)], 0xE7EFCF)
        for y in -9...9 {
            let width = Int(sqrt(Double(91 - y * y)))
            scene.blocks([(126 - width, 15 + y, 2 * width + 1, 1)], 0xFFE29C)
        }
        for (x, y) in [(73, 6), (120, 21), (95, 14), (61, 28)] {
            scene.blocks([(x, y, 13, 1), (x + 2, y - 1, 9, 1), (x + 4, y - 2, 4, 1)], 0xFFF7DD)
        }
        for x in stride(from: 0, to: 150, by: 2) {
            let ridge = x < 60 ? 41 : 36 - Int(sin(Double(x - 77) * 0.09) * 4) - (x - 60) / 18
            scene.blocks([(x, ridge, 2, 46 - ridge)], 0xABCDA0)
            let hill = x < 60 ? 43 : 40 - Int(sin(Double(x) * 0.11) * 2) - (x - 60) / 24
            scene.blocks([(x, hill, 2, 46 - hill)], 0x7AAA82)
        }
        for (x, y) in [(66, 39), (74, 36), (80, 38), (135, 33), (143, 31), (147, 36)] {
            scene.blocks([(x, y, 1, min(8, 46 - y)), (x - 1, y + 2, 3, 2), (x - 2, y + 4, 5, 2)], 0x4E866B)
        }
        scene.blocks([(0, 44, 150, 2), (84, 43, 53, 1)], 0x3D725D)
        for x in [6, 17, 41, 58, 68, 91, 130, 137, 142] {
            scene.blocks([(x, 42, 1, 2)], 0x4E866B)
            scene.blocks([(x, 41, 1, 1)], 0xFFE49B)
        }
    }
}
