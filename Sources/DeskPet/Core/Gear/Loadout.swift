import Foundation

/// This object is responsible for answering for all of one pet's gear options at once: it combines the options of what
/// the pet wears (multiplying factors, adding bonuses), so behaviors ask the loadout instead of looking at hats.
/// An empty loadout answers "no change" to everything.
struct Loadout {
    private let perks: [GearPerk]

    /// 지금은 모자 옵션만 (손 소품 옵션은 2단계)
    init(hat: HatKind?) {
        perks = [hat.flatMap(HatPerks.perk)].compactMap { $0 }
    }

    static let empty = Loadout(hat: nil)

    var isEmpty: Bool { perks.isEmpty }
    /// 기록용 옵션 이름들
    var ids: [String] { perks.map(\.id) }

    func everyday(_ choice: EverydayChoice) -> Double {
        perks.reduce(1) { $0 * $1.everyday(choice) }
    }

    func raidWeight(_ attack: RaidAttack) -> Double {
        perks.reduce(1) { $0 * $1.raidWeight(attack) }
    }

    var approachPace: CGFloat { perks.reduce(1) { $0 * $1.approachPace } }
    var restPace: Double { perks.reduce(1) { $0 * $1.restPace } }
    var recoilPace: CGFloat { perks.reduce(1) { $0 * $1.recoilPace } }
    var stompLift: CGFloat { perks.reduce(0) { $0 + $1.stompLift } }
    var throwBonus: Double { perks.reduce(0) { $0 + $1.throwBonus } }

    func projectile(instead standard: ProjectileKind) -> ProjectileKind {
        perks.reduce(standard) { $1.projectile(instead: $0) }
    }

    /// 가장 짧은 응원 간격
    var cheerInterval: TimeInterval? { perks.compactMap(\.cheerInterval).min() }
    var leadsTrain: Bool { perks.contains { $0.leadsTrain } }
    /// 마을에서 맡는 말 (첫 옵션의 것)
    var villageRole: VillageRole? { perks.lazy.compactMap(\.villageRole).first }

    func shape(_ aura: inout RaidAura) {
        perks.forEach { $0.shape(&aura) }
    }
}

extension Pet {
    /// 쓴 모자에서 만든 장비 옵션 (가벼워 매번 만듦, 저장하지 않음)
    var loadout: Loadout { Loadout(hat: hat) }
}
