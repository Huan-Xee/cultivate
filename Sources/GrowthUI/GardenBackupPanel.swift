import AppKit
import GrowthCore
import UniformTypeIdentifiers

@MainActor
enum GardenBackupPanel {
    static func export(_ model: GardenModel) {
        let panel = NSSavePanel()
        panel.title = "导出专注记录和收藏"
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "生长-" + FocusDates.key(for: Date()) + ".json"
        panel.prompt = "导出"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.exportBackup(to: url)
        } catch {
            showError("导出失败", error)
        }
    }

    static func restore(_ model: GardenModel) {
        let panel = NSOpenPanel()
        panel.title = "选择「生长」存档"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.prompt = "查看备份"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let incoming = try GardenFile.readBackup(url)
            let alert = NSAlert()
            alert.messageText = "用这份备份替换当前存档？"
            alert.informativeText = """
            备份中已有 \(incoming.collection.count) 款收藏，累计专注 \(clockText(GardenClock(incoming).focusSeconds))。

            将先自动备份当前进度，再完整恢复所选存档。未结束的计时会以暂停状态恢复。
            """
            alert.addButton(withTitle: "导入并替换")
            alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            let archive = try model.restoreBackup(incoming)
            let done = NSAlert()
            done.messageText = "已恢复存档"
            done.informativeText = "当前计时盆为" + incoming.selected.name + "，已恢复 \(incoming.displays.count) 盆展示收藏。"
            done.addButton(withTitle: "完成")
            if let archive {
                done.addButton(withTitle: "查看原存档")
                if done.runModal() == .alertSecondButtonReturn {
                    NSWorkspace.shared.activateFileViewerSelecting([archive])
                }
            } else {
                done.runModal()
            }
        } catch {
            showError("导入失败，当前存档已保留", error)
        }
    }

    private static func showError(_ message: String, _ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
