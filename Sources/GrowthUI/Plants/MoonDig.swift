import SwiftUI

private let skull = PixelStamp([
    "111...................", ".231......1111........",
    "..231...12233311......", "...231.12344333311....",
    "...1231233334433331...", "....122334433333231111",
    "....123341113333333321", "...123331...1233313221",
    "....122331112223333311", ".....1222222221111111.",
    "......123331..3..3....", ".......123321111...1..",
    "........122333333321..", "..........111111111..."
])

private enum LunarSpecimen {
    static let amberShell = BotanicalDrawing { stone in
        let outline = [pt(30,130),pt(46,88),pt(89,56),pt(133,42),pt(181,61),pt(210,104),
                       pt(198,153),pt(170,180),pt(124,196),pt(75,186),pt(42,163)]
        stone.pixelPolygon(outline, 0xA94F24)
        let facets: [UInt32] = [0xFFB34C,0xFFCA63,0xFFEAA5,0xFFAC39,0xEC762A,0xB94820,
                                0xF2A134,0xC96A29,0xE78021,0xCE6123,0xE58C2D]
        for i in outline.indices {
            let first = outline[i], last = outline[(i + 1) % outline.count]
            stone.pixelPolygon([first, last, pt(126,124)], facets[i])
        }
        stone.pixelLine([pt(40,122),pt(51,94),pt(89,62),pt(131,48)], width: 3, 0xFFED92)
    }
    static let amber: [UInt32: UInt32] = [
        0x545675:0x864221, 0xAAA2AE:0xF0AD4F, 0xCAC0BC:0xFFE18A, 0x8B869E:0xC6732C, 0x76768F:0xAD602B,
        0xC5BBC0:0xFFE7AC, 0x696578:0xD68C2C, 0x49485F:0x8F4422, 0x575468:0xA45320, 0x38394E:0x633317,
        0x414053:0x6D3C2A, 0x88839A:0xCA7731, 0x7A758D:0xD89042, 0x96909C:0xEDAF52, 0x746371:0x803E21,
        0xC5AB90:0xF6B452, 0xF9E5B9:0xFFF3B1, 0x856F75:0x935022, 0xB59A85:0xD78339, 0xE7CBA0:0xFFDA85
    ]
    static let crystal: [UInt32: UInt32] = [
        0x545675:0x353862, 0xAAA2AE:0x7D94BD, 0xCAC0BC:0xBDD3F1, 0x8B869E:0x676EAC, 0x76768F:0x4A588F,
        0xC5BBC0:0xBFDEFA, 0x696578:0x4C5384, 0x49485F:0x2A2D5D, 0x575468:0x3B4177, 0x38394E:0x272346,
        0x414053:0x2C265F, 0x88839A:0x7573B0, 0x7A758D:0x806FA7, 0x96909C:0x9C9CE2, 0x746371:0x435284,
        0xC5AB90:0x8ACEEA, 0xF9E5B9:0xD0F7FF, 0x856F75:0x4D659E, 0xB59A85:0x7AA4CB, 0xE7CBA0:0xC7EDFF
    ]
    static let spine = [pt(150,96),pt(143,101),pt(136,107),pt(127,111),pt(117,112),pt(106,114),
                        pt(95,117),pt(86,123),pt(79,131),pt(76,141),pt(79,151),pt(86,158),
                        pt(97,162),pt(107,161),pt(116,157),pt(122,151),pt(122,145),pt(118,142)]
    static let outline = [pt(43,153),pt(47,124),pt(62,108),pt(66,87),pt(86,82),pt(100,65),
                          pt(126,59),pt(142,66),pt(156,65),pt(177,81),pt(181,98),
                          pt(195,115),pt(191,139),pt(178,158),pt(169,178),pt(152,184),
                          pt(142,195),pt(103,199),pt(81,186),pt(68,182),pt(63,171)]
    static let sand = BotanicalDrawing { rock in
        rock.pixelPolygon(outline, 0x545675)
        let upper = outline.map { pt(118 + ($0.x - 118) * 0.96, 122 + ($0.y - 122) * 0.92 - 3) }
        rock.pixelPolygon(upper, 0xAAA2AE)
        rock.pixelPolygon([pt(47,139),pt(67,111),pt(74,87),pt(102,74),pt(133,64),pt(148,72),
                           pt(110,88),pt(84,111),pt(71,140)], 0xCAC0BC)
        rock.pixelPolygon([pt(64,162),pt(91,171),pt(122,162),pt(149,148),pt(183,134),
                           pt(172,161),pt(144,182),pt(108,191),pt(79,180)], 0x8B869E)
        for (x,y,r) in [(81,99,6),(159,91,5),(65,149,7),(176,126,6),(97,178,5),(132,78,4),(147,157,8),(113,120,5)] {
            let c = CGFloat(r), x = CGFloat(x), y = CGFloat(y)
            rock.pixelPolygon([pt(x-c,y),pt(x-2,y-c/2),pt(x+c,y-c/2),pt(x+c,y+2),pt(x,y+c/2),pt(x-c,y+2)], 0x76768F)
            rock.pixelLine([pt(x-c,y+2),pt(x-2,y+c/2+1),pt(x+c,y+1)], width: 2, 0xC5BBC0)
        }
        rock.pixelLine([pt(116,145),pt(120,141),pt(125,141)], width: 4, 0xF4DCAC)
    }
    static let excavation = BotanicalDrawing { rock in
        let inset = outline.map { pt(120 + ($0.x - 120) * 0.88, 129 + ($0.y - 129) * 0.88) }
        rock.pixelPolygon(inset, 0x696578)
        let floor = inset.map { pt(120 + ($0.x - 120) * 0.91, 128 + ($0.y - 128) * 0.9) }
        rock.pixelPolygon(floor, 0x49485F)
        rock.pixelPolygon([pt(63,155),pt(83,145),pt(110,145),pt(134,136),pt(174,113),pt(157,143),
                           pt(133,162),pt(91,172),pt(74,165)], 0x575468)
        rock.pixelPolygon([pt(67,147),pt(71,144),pt(75,145),pt(76,149),pt(70,151)], 0x38394E)
        rock.pixelLine([pt(68,149),pt(71,151),pt(75,149)], width: 2, 0x88839A)
        rock.pixelPolygon([pt(149,146),pt(155,142),pt(163,142),pt(166,146),pt(161,150),pt(153,150)], 0x414053)
        rock.pixelLine([pt(150,148),pt(154,150),pt(161,150),pt(165,147)], width: 2, 0x7A758D)
        rock.blocks([(77,120,3,2),(154,110,4,2),(84,151,3,2),(157,140,3,2),
                     (94,165,3,2),(129,93,3,2),(142,164,4,2),(169,121,2,2)], 0x96909C)

        func bone(_ points: [CGPoint], _ width: CGFloat) {
            rock.pixelLine(points, width: width + 2, 0x746371)
            rock.pixelLine(points, width: width, 0xC5AB90)
            rock.pixelLine(points.map { pt($0.x, $0.y - 1) }, width: max(1, width - 2), 0xF9E5B9)
        }
        // Folded wing with three fine fingers, partly behind a row of arched ribs.
        bone([pt(119,111), pt(114,99), pt(99,83), pt(90,86)], 4)
        for tip in [pt(76,104), pt(84,106), pt(94,103)] { bone([pt(90,86),tip], 2) }
        for i in 1..<spine.count {
            let a = spine[i-1], b = spine[i], width = CGFloat(i <= 9 ? 5 : (i < 15 ? 4 : 2))
            bone([a, pt(a.x + (b.x-a.x) * 0.75, a.y + (b.y-a.y) * 0.75)], width)
        }
        for (i, start) in spine[3...8].enumerated() {
            let extent = Double(15 - i)
            bone([start,pt(start.x+6,start.y+8),pt(start.x+7,start.y+extent),
                  pt(start.x+3,start.y+extent+4)], 3)
        }
        bone([pt(132,110),pt(146,118),pt(141,129),pt(146,133)], 3)
        bone([pt(143,129),pt(151,130)], 2)
        bone([pt(95,120),pt(105,131),pt(99,140),pt(106,144)], 3)
        bone([pt(144,87),pt(139,79),pt(138,74)], 3)
        rock.stamp(skull, at: pt(138,75), cell: CGSize(width: 1.85, height: 1.8), anchor: .zero,
                   palette: [0x856F75,0xB59A85,0xE7CBA0,0xFFF0C6])
    }
}

extension BotanicalDrawing {
    mutating func moonDig(_ p: Double) {
        let minerals: [UInt32: UInt32]
        switch variant {
        case .original: minerals = [:]
        case .second: minerals = LunarSpecimen.amber
        case .mutation:
            minerals = [0x856F75:0x681F44,0xB59A85:0xDC5B54,0xE7CBA0:0xFF9961,0xFFF0C6:0xFFF6B0,
                        0xA6A8B5:0xA24457,0xC2C1BA:0xDB745F]
        case .fourth: minerals = LunarSpecimen.crystal
        }
        if variant == .mutation {
            let g = ease(p, 0.26, 0.89)
            let planet = PixelStamp(["....1111....","..11333311..",".1333344331.","133322233331","122222222331","111111222221","122332111111",".1222222221.","..11222211..","....1111...."])
            stamp(planet, at: pt(66,91 - 50 * g - motion.pulse * 8), cell: CGSize(width: g*4,height: g*4),
                  anchor: pt(0.5,0.5), palette: [0x81354D,0xD95848,0xFB955F,0xFFCC8D])
        }
        let lifted = 0.12 + 0.88 * ease(p, 0, 0.52)
        let transform = CGAffineTransform(translationX: 120, y: 197)
            .scaledBy(x: lifted, y: lifted).translatedBy(x: -120, y: -197)
        if variant == .second {
            let size = ease(p, 0.15, 0.72)
            if size > 0 {
                let shell = CGAffineTransform(translationX: 120, y: 197)
                    .scaledBy(x: size, y: size).translatedBy(x: -120, y: -197)
                overlay(LunarSpecimen.amberShell, transform: shell)
            }
        } else if variant == .fourth {
            crystalCluster(p)
        }
        overlay(LunarSpecimen.sand, transform: transform, palette: minerals)
        let uncovered = max(0, (p - 0.04) / 0.96)
        guard uncovered > 0 else { return }
        if uncovered >= 1 {
            overlay(LunarSpecimen.excavation, transform: transform, palette: minerals)
            mineralHighlights(p)
            if motion.isMoving { scanSpine() }
            return
        }
        // A stepped excavation front fans outward from the first exposed tail fragment.
        var aperture = Path()
        let radius = 98 * uncovered
        for row in stride(from: 60, to: 198, by: 2) {
            let dy = (Double(row) - 145) * 1.24
            guard abs(dy) < radius else { continue }
            let half = sqrt(radius * radius - dy * dy)
            let grit = Double(abs(row / 2 % 5 - 2))
            let left = floor((119 - half + grit) / 2) * 2
            let right = ceil((119 + half - grit) / 2) * 2
            if right > left { aperture.addRect(CGRect(x: left, y: Double(row), width: right-left, height: 2)) }
        }
        overlay(LunarSpecimen.excavation, transform: transform, through: aperture, palette: minerals)
        mineralHighlights(p)
    }

    private mutating func crystalCluster(_ p: Double) {
        for (index, pair) in [(pt(65,146), pt(26,95)), (pt(70,130), pt(48,51)),
                              (pt(110,98), pt(112,22)), (pt(167,121), pt(201,63)),
                              (pt(173,143), pt(215,116))].enumerated() {
            let amount = ease(p, 0.32 + Double(index) * 0.07, 0.96)
            guard amount > 0 else { continue }
            let base = pair.0
            let tip = pt(base.x + (pair.1.x - base.x) * amount,
                         base.y + (pair.1.y - base.y) * amount - motion.pulse * 6)
            let shoulder = pt(tip.x + (base.x - tip.x) * 0.29, tip.y + (base.y - tip.y) * 0.29)
            let halfWidth = amount * 12 / max(1, hypot(base.x - tip.x, base.y - tip.y))
            let dx = (base.y - tip.y) * halfWidth, dy = (base.x - tip.x) * halfWidth
            let left = pt(shoulder.x - dx, shoulder.y + dy)
            let right = pt(shoulder.x + dx, shoulder.y - dy)
            pixelPolygon([base, left, tip, right], 0x495195)
            pixelPolygon([base, left, tip, shoulder], 0x658CD4)
            pixelPolygon([left, tip, right, shoulder], night ? 0xDFECFF : 0x98E2F4)
            pixelLine([tip, shoulder, base], width: 2, 0xC2FAFF)
        }
    }

    private mutating func mineralHighlights(_ p: Double) {
        if variant == .second && p > 0.48 {
            let facets = ease(p, 0.48, 0.94)
            let glint = motion.pulse * 8
            for (x, y, length) in [(77.0, 94.0, 45.0), (109, 74, 28), (174, 116, 52), (161, 153, 31)] {
                let glass = Path { path in
                    path.move(to: pt(x + glint, y))
                    path.addLine(to: pt(x - 0.55 * length + glint, y + length))
                }.strokedPath(StrokeStyle(lineWidth: 5, lineCap: .square))
                fill(glass, 0xFFF4AC, opacity: 0.45 * facets)
            }
        }
        if night && p > 0.85 {
            let glow = ease(p, 0.85, 1)
            fill(Path(CGRect(x: 152, y: 85, width: 9, height: 9)), 0xADEAFF, opacity: 0.28 * glow)
            fill(Path(CGRect(x: 155, y: 88, width: 4, height: 4)), 0xE7FFFF, opacity: glow)
        }
    }

    private mutating func scanSpine() {
        let bones = LunarSpecimen.spine
        let count = Double(bones.count - 1)
        let front = (1 - motion.phase) * (count + 3) - 2
        for (i, joint) in bones.enumerated().dropLast() {
            let brightness = max(0, 1 - abs(Double(i) - front) / 2.6)
            guard brightness > 0 else { continue }
            let a = joint, b = bones[i + 1]
            let path = Path { path in
                path.move(to: a)
                path.addLine(to: b)
            }.strokedPath(StrokeStyle(lineWidth: 5, lineCap: .square))
            fill(path, 0xBAFFF0, opacity: brightness)
            fill(Path(CGRect(x: a.x - 2, y: a.y - 2, width: 4, height: 4)), 0xF5FFDB, opacity: brightness)
        }
    }
}
