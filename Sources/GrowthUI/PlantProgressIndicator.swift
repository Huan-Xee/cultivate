import AppKit

/// A single pixel-art row in the transparent strip below the planter's feet.
@MainActor
final class PlantProgressIndicator: NSView {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    private(set) var progress: Double = 0
    private(set) var showBar = true
    private(set) var showPercent = true

    static func percent(for progress: Double) -> Int {
        Int((min(1, max(0, progress)) * 100).rounded(.down))
    }

    func configure(progress: Double, showBar: Bool, showPercent: Bool) {
        let value = min(1, max(0, progress))
        guard self.progress != value || self.showBar != showBar || self.showPercent != showPercent else { return }
        self.progress = value
        self.showBar = showBar
        self.showPercent = showPercent
        isHidden = !showBar && !showPercent
        let row = CGRect(x: 64, y: 251, width: 112, height: 13)
        setNeedsDisplay(row.applying(PlantCanvas.transform(fitting: bounds.size)).integral)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard (showBar || showPercent), let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.concatenate(PlantCanvas.transform(fitting: bounds.size))
        context.setShouldAntialias(false)

        let center = CGPoint(x: 120, y: 258)
        let barWidth: CGFloat = 54
        let cell: CGFloat = 1.25
        let label = "\(Self.percent(for: progress))%"
        let labelWidth = CGFloat(7 * label.count - 2) * cell
        // Keep the bar stationary as the number of digits changes.
        let labelSlot: CGFloat = 26 * cell
        let gap: CGFloat = 6
        let both = showBar && showPercent
        let rowWidth = both ? barWidth + gap + labelSlot : (showBar ? barWidth : labelWidth)
        let start = center.x - rowWidth / 2

        if showBar {
            let bar = CGRect(x: start, y: center.y - 3, width: barWidth, height: 6)
            context.setFillColor(Self.outline)
            context.fill([bar.insetBy(dx: 1, dy: 0), bar.insetBy(dx: 0, dy: 1)])
            let track = bar.insetBy(dx: 1.5, dy: 1.5)
            context.setFillColor(Self.track)
            context.fill(track)
            context.setFillColor(Self.leaf)
            context.fill(CGRect(x: track.minX, y: track.minY, width: track.width * progress, height: track.height))
        }

        if showPercent {
            let x = both ? start + barWidth + gap + (labelSlot - labelWidth) / 2 : start
            let top = center.y - 7 * cell / 2
            var pixels: [CGRect] = []
            for (index, character) in label.enumerated() {
                guard let glyph = Self.glyphs[character] else { continue }
                for (line, bits) in glyph.enumerated() {
                    for column in 0..<5 where bits & (16 >> column) != 0 {
                        pixels.append(CGRect(x: x + CGFloat(index * 7 + column) * cell,
                                             y: top + CGFloat(line) * cell, width: cell, height: cell))
                    }
                }
            }
            context.setFillColor(Self.outline)
            context.fill(pixels.map { $0.insetBy(dx: -0.65, dy: -0.65) })
            context.setFillColor(Self.letter)
            context.fill(pixels)
        }
    }

    private static let glyphs: [Character: [Int]] = [
        "0": [14,17,17,17,17,17,14], "1": [4,12,4,4,4,4,14],
        "2": [14,17,1,2,4,8,31],     "3": [30,1,1,14,1,1,30],
        "4": [2,6,10,18,31,2,2],     "5": [31,16,16,30,1,1,30],
        "6": [14,16,16,30,17,17,14], "7": [31,1,2,4,8,8,8],
        "8": [14,17,17,14,17,17,14], "9": [14,17,17,15,1,1,14],
        "%": [25,25,2,4,8,19,19]
    ]
    private static let outline = NSColor(srgbRed: 0.16, green: 0.20, blue: 0.17, alpha: 1).cgColor
    private static let track = NSColor(srgbRed: 0.48, green: 0.53, blue: 0.45, alpha: 1).cgColor
    private static let leaf = NSColor(srgbRed: 0.74, green: 0.87, blue: 0.55, alpha: 1).cgColor
    private static let letter = NSColor(srgbRed: 1, green: 0.98, blue: 0.88, alpha: 1).cgColor
}
