import Foundation

/// This object is responsible for which option each hat carries. Data only; the options themselves are the small
/// types below, each changing only what its hat promises.
enum HatPerks {
    private static let table: [String: GearPerk] = [
        "leaf_cap": NimblePerk(),
        "acorn_cap": SturdyPerk(),
        "feather_band": LightPerk(),
        "bow": KindPerk(),
        "flower_crown": MellowPerk(),
        "candy_pin": PeppyPerk(),
        "star_hat": MysticPerk(),
        "crown": LeaderPerk(),
    ]

    static func perk(for hat: HatKind) -> GearPerk? {
        table[hat.id]
    }

    /// 메뉴 줄: "이름 (옵션: 효과)"
    static func label(of hat: HatKind, in language: MenuLanguage) -> String {
        guard let perk = perk(for: hat) else { return hat.name(in: language) }
        return "\(hat.name(in: language)) (\(perk.title(in: language)): \(perk.summary(in: language)))"
    }
}

extension ProjectileKind {
    /// 별똥 (별 모자): 곧게 날아가는 별
    static let shootingStar = ProjectileKind(
        name: "shooting_star",
        rows: ["...y....", "..yyy...", "yyywyyy.", ".yywyy..", "..yyy...", ".yy.yy..", "yy...yy.", "........"],
        palette: ["y": 0xFFD23F, "w": 0xFFF6D0],
        gravity: 0, spin: 10, speed: 700
    )
}

/// This object is responsible for the leaf cap's Nimble option: more jumps, more leaping strikes in a raid.
struct NimblePerk: GearPerk {
    let id = "nimble"
    var villageRole: VillageRole? { .resource(.decor) }
    func title(in language: MenuLanguage) -> String { language == .korean ? "날쌘" : "Nimble" }
    func summary(in language: MenuLanguage) -> String { language == .korean ? "점프 늘어남" : "more jumps" }
    func everyday(_ choice: EverydayChoice) -> Double { choice == .jump ? 1.5 : 1 }
    func raidWeight(_ attack: RaidAttack) -> Double { attack == .leap ? 2 : 1 }
}

/// This object is responsible for the acorn cap's Sturdy option: quicker to duel, fond of charging, barely knocked back.
struct SturdyPerk: GearPerk {
    let id = "sturdy"
    var villageRole: VillageRole? { .resource(.stone) }
    func title(in language: MenuLanguage) -> String { language == .korean ? "단단한" : "Sturdy" }
    func summary(in language: MenuLanguage) -> String { language == .korean ? "박치기 늘어남" : "more charges" }
    func everyday(_ choice: EverydayChoice) -> Double { choice == .duel ? 2 : 1 }
    func raidWeight(_ attack: RaidAttack) -> Double { attack == .charge ? 2 : 1 }
    var recoilPace: CGFloat { 0.5 }
}

/// This object is responsible for the feather band's Light option: clings under windows more, stomps from higher up.
struct LightPerk: GearPerk {
    let id = "light"
    func title(in language: MenuLanguage) -> String { language == .korean ? "가벼운" : "Light" }
    func summary(in language: MenuLanguage) -> String { language == .korean ? "밟기 늘어남" : "more stomps" }
    func everyday(_ choice: EverydayChoice) -> Double { choice == .cling ? 1.5 : 1 }
    func raidWeight(_ attack: RaidAttack) -> Double { attack == .stomp ? 2 : 1 }
    var stompLift: CGFloat { 20 }
}

/// This object is responsible for the bow's Kind option: follows friends more, cheers a nearby fighter while resting.
struct KindPerk: GearPerk {
    let id = "kind"
    var villageRole: VillageRole? { .resource(.flower) }
    func title(in language: MenuLanguage) -> String { language == .korean ? "다정한" : "Kind" }
    func summary(in language: MenuLanguage) -> String { language == .korean ? "친구 응원" : "cheers friends" }
    func everyday(_ choice: EverydayChoice) -> Double { choice == .followFriend ? 1.75 : 1 }
    var cheerInterval: TimeInterval? { 8 }
}

/// This object is responsible for the flower crown's Mellow option: rests more, and its calm slows the monster.
struct MellowPerk: GearPerk {
    let id = "mellow"
    var villageRole: VillageRole? { .resource(.wood) }
    func title(in language: MenuLanguage) -> String { language == .korean ? "느긋한" : "Mellow" }
    func summary(in language: MenuLanguage) -> String { language == .korean ? "몬스터 느려짐" : "slows monsters" }
    func everyday(_ choice: EverydayChoice) -> Double { choice == .rest ? 1.5 : 1 }
    func shape(_ aura: inout RaidAura) { aura.bossPace = min(aura.bossPace, 0.8) }
}

/// This object is responsible for the candy pin's Peppy option: sprints more, closes in faster, rests less.
struct PeppyPerk: GearPerk {
    let id = "peppy"
    var villageRole: VillageRole? { .resource(.brick) }
    func title(in language: MenuLanguage) -> String { language == .korean ? "들뜬" : "Peppy" }
    func summary(in language: MenuLanguage) -> String { language == .korean ? "빨라짐" : "faster" }
    func everyday(_ choice: EverydayChoice) -> Double { choice == .sprint ? 2 : 1 }
    var approachPace: CGFloat { 1.3 }
    var restPace: Double { 0.8 }
}

/// This object is responsible for the star hat's Mystic option: more skill leaps, and shooting stars instead of weapons.
struct MysticPerk: GearPerk {
    let id = "mystic"
    func title(in language: MenuLanguage) -> String { language == .korean ? "신비한" : "Mystic" }
    func summary(in language: MenuLanguage) -> String { language == .korean ? "별똥 던지기" : "throws stars" }
    func everyday(_ choice: EverydayChoice) -> Double { choice == .skillLeap ? 1.5 : 1 }
    func raidWeight(_ attack: RaidAttack) -> Double { attack == .throw ? 3 : 1 }
    var throwBonus: Double { 1 }
    func projectile(instead standard: ProjectileKind) -> ProjectileKind { .shootingStar }
}

/// This object is responsible for the crown's Leader option: leads trains, rallies the party and shortens everyone's rests.
struct LeaderPerk: GearPerk {
    let id = "leader"
    var villageRole: VillageRole? { .announcer }
    func title(in language: MenuLanguage) -> String { language == .korean ? "대장" : "Leader" }
    func summary(in language: MenuLanguage) -> String { language == .korean ? "모두 힘냄" : "rallies all" }
    var leadsTrain: Bool { true }
    func shape(_ aura: inout RaidAura) {
        aura.restPace = min(aura.restPace, 0.9)
        aura.rallies = true
    }
}
