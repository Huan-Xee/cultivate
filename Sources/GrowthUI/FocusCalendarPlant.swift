import SwiftUI

/// Miniatures share a soil line, so a month reads like a garden when scanned across rows.
struct FocusPlant: View {
    let stage: Int

    static let stages: [(seconds: TimeInterval, label: String)] = [
        (0, "不足 15 分"), (15 * 60, "15 分起"), (30 * 60, "30 分起"),
        (60 * 60, "1 小时起"), (120 * 60, "2 小时起")
    ]

    static func stage(for seconds: TimeInterval) -> Int? {
        guard seconds > 0 else { return nil }
        return stages.lastIndex { seconds >= $0.seconds }
    }

    private static let drawings = stages.indices.map { index in
        BotanicalDrawing { icon in
            let leaves = [".12....", "12221..", ".12321.", "...1121"]
            let leaf = PixelStamp(leaves)
            let greens: [UInt32] = [0x376C50, 0x73A958, 0xACC971]
            icon.blocks([(3, 15, 11, 1), (5, 14, 7, 1)], 0x89634B)
            icon.blocks([(6, 14, 3, 1)], 0xCB9167)
            if index == 0 {
                icon.blocks([(7, 12, 3, 2), (8, 11, 2, 1)], 0x986533)
                icon.blocks([(8, 11, 2, 1), (8, 12, 1, 1)], 0xE4B95E)
                return
            }
            let top = [0, 11, 8, 6, 5][index]
            icon.blocks([(8, top, 1, 14 - top)], 0x376C50)
            for level in 0..<(index == 1 ? 1 : 2) {
                for direction in [-1.0, 1.0] {
                    let size = index == 1 || level == 1 ? 0.74 : 1.0
                    let baseY = 13 - Double(level * 4) + (direction < 0 ? -1.0 : 0)
                    icon.stamp(leaf, at: pt(8.5, baseY), cell: CGSize(width: direction * size, height: size),
                               anchor: pt(1, 1), palette: greens)
                }
            }
            if index == 3 {
                icon.blocks([(7, 4, 3, 2), (8, 3, 1, 4)], 0xC55F58)
                icon.blocks([(8, 4, 1, 1)], 0xFFAF84)
            } else if index == 4 {
                let flower = PixelStamp(["..111..", ".12221.", "1223221", "1234321", "1223221", ".12221.", "..111.."])
                icon.stamp(flower, at: pt(5, 0), cell: CGSize(width: 1, height: 1), anchor: .zero,
                           palette: [0xB55047, 0xF2866D, 0xEEAE44, 0xFFF0A6])
            }
        }
    }

    var body: some View {
        PlantCanvas(drawing: Self.drawings[stage], viewport: CGRect(x: 0, y: 0, width: 17, height: 17))
    }
}
