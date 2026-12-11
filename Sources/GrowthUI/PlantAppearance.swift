import GrowthCore

extension PlantVariant {
    func name(for plant: Species) -> String {
        guard self != .original else { return "原生" }
        if self == .mutation { return plant.mutationName }
        let pair: (String, String)
        switch plant {
        case .pothos: pair = ("银斑垂藤", "琥珀花环")
        case .cactus: pair = ("蜜桃双花", "霜蓝星冠")
        case .sunflower: pair = ("赤霞", "蓝星双日")
        case .strawberry: pair = ("白桃", "紫晶三果")
        case .fern: pair = ("铜羽", "冰川扇")
        case .pea: pair = ("紫荚", "金铃")
        case .tulip: pair = ("黑丝绒", "暮雪双生")
        case .lastTram: pair = ("樱花站", "极地列车")
        case .moonDig: pair = ("琥珀封存", "星晶龙脊")
        case .lilyOfTheValley: pair = ("粉露", "双枝月铃")
        case .nightBloom: pair = ("绯霞", "星河重瓣")
        }
        return self == .second ? pair.0 : pair.1
    }
}
