public enum GardenVisitor: String, Codable, CaseIterable, Identifiable {
    case butterfly, bee, ladybug, bird, cat

    public var id: Self { self }
    public var name: String {
        switch self {
        case .butterfly: return "蝴蝶"
        case .bee: return "蜜蜂"
        case .ladybug: return "瓢虫"
        case .bird: return "小鸟"
        case .cat: return "橘猫"
        }
    }
}

public enum GardenSecret: String, Codable, CaseIterable, Identifiable {
    case satellite, petals, constellation, chimes, honey, lanterns

    public var id: Self { self }

    private var pairing: (species: Species, variant: PlantVariant, planter: Planter) {
        switch self {
        case .satellite: return (.moonDig, .original, .moon)
        case .petals: return (.lastTram, .second, .koi)
        case .constellation: return (.nightBloom, .fourth, .horizon)
        case .chimes: return (.lilyOfTheValley, .fourth, .aurora)
        case .honey: return (.sunflower, .original, .willow)
        case .lanterns: return (.pothos, .second, .lantern)
        }
    }

    public var species: Species { pairing.species }
    public var variant: PlantVariant { pairing.variant }
    public var planter: Planter { pairing.planter }

    public var name: String {
        switch self {
        case .satellite: return "绕月小卫星"
        case .petals: return "樱雨到站"
        case .constellation: return "星河初绽"
        case .chimes: return "极光风铃"
        case .honey: return "蜂蜜工坊"
        case .lanterns: return "萤灯集会"
        }
    }

    public var hint: String {
        switch self {
        case .satellite: return "最初的月面化石，等待一弯金月。"
        case .petals: return "粉色车站的花瓣，想落进锦鲤的池塘。"
        case .constellation: return "开在星河里的昙花，向黑洞借了一束光。"
        case .chimes: return "两枝蓝白花钟，在极光下轻轻摇摆。"
        case .honey: return "金色向日葵旁，麦穗编成了小蜂房。"
        case .lanterns: return "银斑绿萝垂下枝叶，等一盏铜灯照亮。"
        }
    }

    public static func match(_ species: Species, _ variant: PlantVariant, _ planter: Planter) -> Self? {
        allCases.first { $0.pairing == (species, variant, planter) }
    }
}
