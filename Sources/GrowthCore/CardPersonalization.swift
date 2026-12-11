import Foundation

public enum CardBack: String, Codable, CaseIterable, Identifiable {
    case forest, moon, sunset

    public var id: Self { self }
    public var name: String {
        switch self {
        case .forest: return "薄雾松林"
        case .moon: return "月夜星图"
        case .sunset: return "落日海岸"
        }
    }
}

public struct CardPersonalization: Codable, Equatable {
    public static let nicknameLimit = 12
    public static let messageLimit = 60

    public let nickname: String
    public let message: String
    public let back: CardBack

    public init(nickname: String = "", message: String = "", back: CardBack = .forest) {
        self.nickname = Self.caption(nickname, limit: Self.nicknameLimit)
        self.message = Self.caption(message, limit: Self.messageLimit)
        self.back = back
    }

    private static func caption(_ value: String, limit: Int) -> String {
        let line = value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return String(line.prefix(limit))
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(nickname: try values.decodeIfPresent(String.self, forKey: .nickname) ?? "",
                  message: try values.decodeIfPresent(String.self, forKey: .message) ?? "",
                  back: try values.decodeIfPresent(CardBack.self, forKey: .back) ?? .forest)
    }
}
