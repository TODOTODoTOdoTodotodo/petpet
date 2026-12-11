import Foundation

/// This object is responsible for checking gear options (stage 1, hats): a bare pet keeps today's weights, each hat
/// changes only what its option promises, thrown weapons stay rare enough, and in a raid the options show up as more
/// charges, shooting stars, a slower monster, a 📣 rally with shorter rests and ♪ cheers that strengthen one blow;
/// a crown-wearing pet at the end of a group leads the train, and menus show each option.
enum GearChecks {
    static func run(_ check: Checker) {
        bare(check)
        hats(check)
        raidTilt(check)
        party(check)
        cheering(check)
        train(check)
        menu(check)
    }

    private static func hat(_ id: String) -> HatKind { HatCatalog.hat(id)! }

    private static func bare(_ check: Checker) {
        check.section("장비 옵션: 모자 없음")
        let empty = Loadout.empty
        check.expect(empty.isEmpty && EverydayChoice.allCases.allSatisfy { empty.everyday($0) == 1 }, "평소 비중 배수 모두 1")
        let weights = RaidAttackBehavior.weights(for: empty)
        check.expect(weights.map(\.attack) == RaidAttackBehavior.attackWeights.map(\.attack)
                     && zip(weights, RaidAttackBehavior.attackWeights).allSatisfy { $0.weight == $1.weight },
                     "레이드 공격 비중 그대로", "\(weights.map(\.weight))")
        check.expect(empty.approachPace == 1 && empty.restPace == 1 && empty.recoilPace == 1 && empty.stompLift == 0
                     && empty.throwBonus == 0 && empty.cheerInterval == nil && !empty.leadsTrain,
                     "속도, 쉬기, 튕김, 밟기 높이, 던지기 피해 그대로")
        check.expect(empty.projectile(instead: .rock) == .rock, "던질 무기는 캐릭터 무기")
        var aura = RaidAura.none
        empty.shape(&aura)
        check.expect(aura == .none, "모두에게 거는 효과 없음")
    }

    private static func hats(_ check: Checker) {
        check.section("장비 옵션: 모자 8종")
        check.expect(HatCatalog.all.allSatisfy { HatPerks.perk(for: $0) != nil }, "모든 모자에 옵션이 있음")
        let expected: [String: EverydayChoice?] = [
            "leaf_cap": .jump, "acorn_cap": .duel, "feather_band": .cling, "bow": .followFriend,
            "flower_crown": .rest, "candy_pin": .sprint, "star_hat": .skillLeap, "crown": nil,
        ]
        for kind in HatCatalog.all {
            let gear = Loadout(hat: kind)
            let changed = EverydayChoice.allCases.filter { gear.everyday($0) != 1 }
            let want = expected[kind.id] ?? nil
            check.expect(changed == (want.map { [$0] } ?? []), "\(kind.id): 평소 선택지 하나만 바꿈", "\(changed)")
            let throwShare = RaidAttackBehavior.weights(for: gear).reduce(into: (0.0, 0.0)) {
                $0.1 += $1.weight
                if $1.attack == .throw { $0.0 += $1.weight }
            }
            check.expect(throwShare.0 / throwShare.1 <= RaidAttackBehavior.maxThrowShare + 1e-9,
                         "\(kind.id): 곁에서 고르는 던지기 35% 이하", "\(throwShare)")
        }
        check.expect(abs(Loadout(hat: hat("bow")).everyday(.followFriend) * BehaviorPlanner.followFriendChance - 0.35) < 1e-9,
                     "리본: 친구 따라가기 0.2 → 0.35")
        check.expect(Loadout(hat: hat("acorn_cap")).raidWeight(.charge) == 2 && Loadout(hat: hat("acorn_cap")).recoilPace == 0.5,
                     "도토리 모자: 박치기 ×2, 튕기는 거리 절반")
        check.expect(Loadout(hat: hat("feather_band")).raidWeight(.stomp) == 2 && Loadout(hat: hat("feather_band")).stompLift == 20,
                     "깃털 머리띠: 밟기 ×2, 높이 +20")
        let candy = Loadout(hat: hat("candy_pin"))
        check.expect(candy.approachPace == 1.3 && candy.restPace == 0.8, "사탕 핀: 다가가기 ×1.3, 쉬기 ×0.8")
        let star = Loadout(hat: hat("star_hat"))
        check.expect(star.raidWeight(.throw) == 3 && star.throwBonus == 1 && star.projectile(instead: .club) == .shootingStar
                     && ProjectileKind.shootingStar.gravity == 0, "별 모자: 던지기 ×3, 피해 +1, 곧게 나는 별똥")
    }

    // MARK: - Raid

    private static func raid(seed: UInt64, pets count: Int, hat wearing: HatKind?) -> (PetRoster, World, [Pet]) {
        let world = Sim.world()
        let roster = PetRoster(planner: BehaviorPlanner(random: SeededRandomSource(seed: seed)))
        roster.skills.isEnabled = false
        roster.raid.bossLooks = { [FakeAppearance(hasAction: true)] }
        let pets = (0..<count).map { index -> Pet in
            let pet = roster.add(appearance: FakeAppearance(hasAction: true), scale: 1.5, in: world)
            pet.position = CGPoint(x: 200 + CGFloat(index) * 70, y: Sim.main.visibleFrame.minY)
            pet.settle(in: world)
            pet.hat = wearing
            return pet
        }
        return (roster, world, pets)
    }

    private static func step(_ roster: PetRoster, _ world: World, seconds: Double, each: () -> Bool = { false }) {
        for _ in 0..<Int(seconds * 60) {
            roster.step(dt: Sim.dt, in: world, cursor: nil)
            if each() { return }
        }
    }

    private static func share(_ attack: RaidAttack, in tally: [RaidAttack: Int]) -> Double {
        Double(tally[attack] ?? 0) / Double(max(tally.values.reduce(0, +), 1))
    }

    private static func raidTilt(_ check: Checker) {
        check.section("장비 옵션: 레이드 공격")
        let (plain, plainWorld, _) = raid(seed: 5, pets: 8, hat: nil)
        plain.raid.summon()
        step(plain, plainWorld, seconds: 30)
        let (sturdy, sturdyWorld, _) = raid(seed: 5, pets: 8, hat: hat("acorn_cap"))
        sturdy.raid.summon()
        step(sturdy, sturdyWorld, seconds: 30)
        check.expect(share(.charge, in: sturdy.raid.tally) > share(.charge, in: plain.raid.tally),
                     "도토리 모자 펫들은 박치기를 더 자주 함",
                     "\(share(.charge, in: sturdy.raid.tally)) vs \(share(.charge, in: plain.raid.tally))")

        let (mystic, mysticWorld, _) = raid(seed: 5, pets: 6, hat: hat("star_hat"))
        mystic.raid.summon()
        var stars = false
        var others = false
        step(mystic, mysticWorld, seconds: 30) {
            for projectile in mystic.projectiles {
                if projectile.kind == .shootingStar { stars = true } else { others = true }
            }
            return false
        }
        check.expect(stars && !others, "별 모자 펫은 별똥만 던짐")
        check.expect(share(.throw, in: mystic.raid.tally) <= RaidAttackBehavior.maxThrowShare + 0.1,
                     "별 모자여도 던지기만 하지는 않음", "\(mystic.raid.tally)")
    }

    private static func party(_ check: Checker) {
        check.section("장비 옵션: 모두에게 거는 효과")
        let (roster, world, pets) = raid(seed: 9, pets: 3, hat: nil)
        pets[0].hat = hat("flower_crown")
        pets[1].hat = hat("flower_crown")
        pets[2].hat = hat("crown")
        var events: [String] = []
        roster.raid.onEvent = { events.append($0) }
        roster.raid.summon()
        var pace: CGFloat = 1
        step(roster, world, seconds: 5) {
            pace = min(pace, roster.raid.boss?.pace ?? 1)
            return false
        }
        check.expect(pace == 0.8, "화관 펫이 둘이어도 몬스터 걸음 ×0.8 한 번", "\(pace)")
        check.expect(roster.raid.aura.restPace == 0.9 && roster.raid.aura.rallies, "왕관: 싸우는 펫 쉬는 시간 ×0.9")
        let rallies = events.filter { $0.hasPrefix(RaidCoordinator.rallyText) }
        check.expect(rallies.count == 1 && rallies[0].contains(pets[2].id), "왕관 펫이 시작에 📣 한 번", "\(rallies)")

        let (bare, bareWorld, _) = raid(seed: 9, pets: 3, hat: nil)
        bare.raid.summon()
        step(bare, bareWorld, seconds: 5)
        check.expect(bare.raid.aura == .none && bare.raid.boss?.pace == 1, "모자가 없으면 효과 없음")
    }

    private static func cheering(_ check: Checker) {
        check.section("장비 옵션: 리본 응원")
        let (roster, world, pets) = raid(seed: 11, pets: 3, hat: nil)
        pets[0].hat = hat("bow")
        var cheers: [String] = []
        roster.raid.onEvent = { if $0.hasPrefix(RaidCoordinator.cheerNote) { cheers.append($0) } }
        roster.raid.summon()
        var boosted = false
        var sang = false
        step(roster, world, seconds: 20) {
            if pets.dropFirst().contains(where: { roster.raid.boost(of: $0.id) > 0 }) { boosted = true }
            if pets[0].speech?.text == RaidCoordinator.cheerNote { sang = true }
            return roster.raid.boss == nil
        }
        check.expect(sang && boosted, "쉬는 동안 곁의 펫에게 ♪, 그 펫 다음 한 번 피해 +1")
        check.expect(!cheers.isEmpty && cheers.count <= 3, "8초에 한 번만 응원", "\(cheers.count)")
        check.expect(roster.raid.boost(of: pets[0].id) == 0, "자기 자신은 응원하지 않음")
    }

    private static func train(_ check: Checker) {
        check.section("장비 옵션: 왕관 기관차")
        let world = Sim.world()
        let roster = PetRoster(planner: BehaviorPlanner(random: SeededRandomSource(seed: 101)))
        let pets = [600, 700, 800].map { x -> Pet in
            let pet = roster.add(appearance: FakeAppearance(), scale: 1.5, in: world)
            pet.position = CGPoint(x: CGFloat(x), y: 80)
            pet.settle(in: world)
            pet.switchTo(IdleBehavior(duration: 999))
            return pet
        }
        pets[0].hat = hat("crown")
        check.expect(roster.trains.depart(pets, world: world, planner: BehaviorPlanner(random: SeededRandomSource(seed: 1))), "출발")
        check.expect(pets[0].behavior is TrainLeadBehavior && pets[1].behavior.trainRank == 1 && pets[2].behavior.trainRank == 2,
                     "무리 왼쪽 끝의 왕관 펫이 그쪽으로 기관차", pets[0].behavior.name)
    }

    private static func menu(_ check: Checker) {
        check.section("장비 옵션: 메뉴")
        check.expect(HatPerks.label(of: hat("leaf_cap"), in: .korean) == "나뭇잎 모자 (날쌘: 점프 늘어남)", "한국어 모자 줄",
                     HatPerks.label(of: hat("leaf_cap"), in: .korean))
        check.expect(HatPerks.label(of: hat("leaf_cap"), in: .english) == "Leaf Cap (Nimble: more jumps)", "영어 모자 줄")
        let texts = HatCatalog.all.flatMap { kind in MenuLanguage.allCases.map { HatPerks.label(of: kind, in: $0) } }
        check.expect(texts.allSatisfy { !$0.contains("·") }, "옵션 문구에 가운뎃점 없음")
    }
}
