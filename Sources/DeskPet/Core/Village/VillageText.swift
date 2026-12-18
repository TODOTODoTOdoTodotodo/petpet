import Foundation

/// This object is responsible for the short noun-style lines pets say about the village and the village menu lines,
/// in Korean and English.
enum VillageText {
    static func howTo(_ resource: VillageResource, _ korean: String, _ english: String, in language: MenuLanguage) -> String {
        "\(resource.icon) = \(language == .korean ? korean : english)"
    }

    static func next(_ building: VillageBuilding?, in language: MenuLanguage) -> String {
        guard let building else { return language == .korean ? "마을 완성" : "Village done" }
        return language == .korean ? "다음: \(building.koreanName)" : "Next: \(building.englishName)"
    }

    /// 모자란 양 (`🪵2 🧱3`)
    static func shortfall(_ items: [(resource: VillageResource, amount: Int)]) -> String {
        items.map { "\($0.resource.icon)\($0.amount)" }.joined(separator: " ")
    }

    static func gained(_ resource: VillageResource, _ amount: Int) -> String {
        "\(resource.icon)+\(amount)"
    }

    static func built(_ building: VillageBuilding, in language: MenuLanguage) -> String {
        language == .korean ? "\(building.koreanName) 완성 🎉" : "\(building.englishName) built 🎉"
    }

    /// 혼잣말 (`오두막까지 🧱1`)
    static func almost(_ building: VillageBuilding, _ resource: VillageResource, _ amount: Int, in language: MenuLanguage) -> String {
        language == .korean ? "\(building.koreanName)까지 \(resource.icon)\(amount)" : "\(building.englishName): \(resource.icon)\(amount) to go"
    }

    /// 오늘 몫 끝 (`오늘 벽돌 끝`)
    static func doneToday(_ resource: VillageResource, in language: MenuLanguage) -> String {
        language == .korean ? "오늘 \(resource.name(in: language)) 끝" : "\(resource.name(in: language)) done today"
    }

    /// 완성을 함께 기뻐함
    static let cheer = "♪"

    static func tomorrow(in language: MenuLanguage) -> String {
        language == .korean ? "내일 또" : "More tomorrow"
    }

    // MARK: - Menu

    static func menuTitle(in language: MenuLanguage) -> String {
        language == .korean ? "🏘️ 마을" : "🏘️ Village"
    }

    /// `다음: 오두막 (🪵9/12 🧱3/8)`
    static func progress(_ building: VillageBuilding?, ledger: VillageLedger, in language: MenuLanguage) -> String {
        guard let building else { return next(nil, in: language) }
        let parts = VillageResource.allCases.compactMap { resource -> String? in
            guard let need = building.needs[resource] else { return nil }
            return "\(resource.icon)\(min(ledger.total(resource), need))/\(need)"
        }
        return "\(next(building, in: language)) (\(parts.joined(separator: " ")))"
    }

    /// `🧱 벽돌 오늘 3/20, 모은 12`
    static func resourceLine(_ resource: VillageResource, ledger: VillageLedger, day: String, in language: MenuLanguage) -> String {
        let today = ledger.earned(resource, on: day)
        return language == .korean
            ? "\(resource.icon) \(resource.name(in: language)) 오늘 \(today)/\(resource.dailyCap), 모은 \(ledger.total(resource))"
            : "\(resource.icon) \(resource.name(in: language)) today \(today)/\(resource.dailyCap), total \(ledger.total(resource))"
    }

    static func depositMenu(in language: MenuLanguage) -> String {
        language == .korean ? "남는 물건 맡기기" : "Hand Over Spare Finds"
    }

    static func depositNone(in language: MenuLanguage) -> String {
        language == .korean ? "남는 물건 없음" : "No spare finds"
    }

    static func depositFull(in language: MenuLanguage) -> String {
        language == .korean ? "오늘 장식 끝" : "Decor done today"
    }

    /// `도토리 (남는 3)`
    static func depositLine(_ item: ItemKind, spare: Int, in language: MenuLanguage) -> String {
        language == .korean ? "\(item.koreanName) (남는 \(spare))" : "\(item.englishName) (\(spare) spare)"
    }

    /// 도감 물건 줄 끝: `(맡김 3)` (맡긴 것이 없으면 빈 문자열)
    static func given(_ count: Int, in language: MenuLanguage) -> String {
        guard count > 0 else { return "" }
        return language == .korean ? " (맡김 \(count))" : " (given \(count))"
    }

    static func builtList(_ buildings: [VillageBuilding], in language: MenuLanguage) -> String {
        let names = buildings.map { $0.name(in: language) }.joined(separator: ", ")
        return language == .korean ? "지은 것: \(names)" : "Built: \(names)"
    }

    static func hide(in language: MenuLanguage) -> String {
        language == .korean ? "마을 숨기기" : "Hide Village"
    }

    static func chatter(in language: MenuLanguage) -> String {
        language == .korean ? "마을 수다" : "Village Chatter"
    }

    static func rightCorner(in language: MenuLanguage) -> String {
        language == .korean ? "오른쪽 구석에 두기" : "Place in Right Corner"
    }
}
