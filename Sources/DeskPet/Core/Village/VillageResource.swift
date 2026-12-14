import Foundation

/// This object is responsible for the five things a village is built from: their emoji, names, daily caps,
/// the order pets prefer when two are equally short (rest first, so a break is suggested before more work),
/// and the small dot picture a pet carries on its head.
enum VillageResource: String, CaseIterable, Codable {
    case wood
    case brick
    case stone
    case decor
    case flower

    var icon: String {
        switch self {
        case .wood: return "🪵"
        case .brick: return "🧱"
        case .stone: return "🪨"
        case .decor: return "🎀"
        case .flower: return "🌼"
        }
    }

    /// 하루에 더 쌓이지 않는 양 (신호를 찍어 내도 하루 몫 이상 자라지 않게 함)
    var dailyCap: Int {
        switch self {
        case .wood: return 16
        case .brick: return 20
        case .stone: return 9
        case .decor: return 5
        case .flower: return 6
        }
    }

    func name(in language: MenuLanguage) -> String {
        switch self {
        case .wood: return language == .korean ? "목재" : "Wood"
        case .brick: return language == .korean ? "벽돌" : "Bricks"
        case .stone: return language == .korean ? "돌" : "Stone"
        case .decor: return language == .korean ? "장식" : "Decor"
        case .flower: return language == .korean ? "꽃" : "Flowers"
        }
    }

    /// 모자란 양이 같을 때 먼저 말할 순서 (쉬라는 말이 일하라는 말보다 먼저)
    static let hintOrder: [VillageResource] = [.flower, .wood, .brick, .stone, .decor]

    /// 펫이 머리에 이고 가는 8×8 도트
    var art: ItemKind {
        let (rows, palette): ([String], [Character: UInt32]) = {
            switch self {
            case .wood:
                return (["........", "..kkkkk.", ".kbbbbbk", "krbrbbbk", "krrbbbbk", ".kbbbbbk", "..kkkkk.", "........"],
                        ["k": 0x4A2E1A, "b": 0x9C6B3C, "r": 0xD8B07A])
            case .brick:
                return (["........", "kkkkkkkk", "krrrkrrk", "kkkkkkkk", "krkrrrrk", "kkkkkkkk", "........", "........"],
                        ["k": 0x6E2A1E, "r": 0xC0533A])
            case .stone:
                return (["........", "...kkk..", "..kgggk.", ".kgwgggk", ".kggggk.", "kggggggk", ".kkkkkk.", "........"],
                        ["k": 0x55555C, "g": 0x9A9AA2, "w": 0xD0D0D6])
            case .decor:
                return (["........", "kk....kk", "kpk..kpk", "kppkkppk", "kpk..kpk", "kk.kk.kk", "...kk...", "........"],
                        ["k": 0xA83A68, "p": 0xF27BA5])
            case .flower:
                return (["........", "..y.y...", ".yyoyy..", "..yyy...", "...g....", "..gg.g..", "...gg...", "........"],
                        ["y": 0xFFE066, "o": 0xF08A24, "g": 0x4E9A3A])
            }
        }()
        return ItemKind(id: "village.\(rawValue)", englishName: name(in: .english), koreanName: name(in: .korean),
                        rows: rows, palette: palette, rarity: .common, weight: 0)
    }
}
