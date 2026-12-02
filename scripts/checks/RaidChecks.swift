import Foundation

/// This object is responsible for checking raids: the two-layer health gauge (red at once, white after 0.5s), summoning
/// a monster about five times a pet's size (capped by the display height) on a random display from a random side, each
/// kind's own health, speed and size, free pets joining (crossing displays when needed) and wearing it down with swings,
/// leaps, stomps, charges and a few thrown weapons until it falls (cheers and a rare item, also when a click lands the
/// last blow), stomps flinging nearby pets, leaving after the time limit or at once during a call, clicks only when
/// turned on, and the scene drawing with its bar.
enum RaidChecks {
    static func run(_ check: Checker) {
        gauge(check)
        summoning(check)
        spawning(check)
        kinds(check)
        fighting(check)
        attacks(check)
        clickFinish(check)
        crossing(check)
        stomping(check)
        leaving(check)
        clicking(check)
        drawing(check)
        schedules(check)
    }

    private static let look = FakeAppearance(hasAction: true)

    /// 첫 모니터 오른쪽에 붙은 모니터
    private static let right = ScreenArea(id: 2, name: "Right", frame: CGRect(x: 1600, y: 0, width: 1600, height: 1000),
                                          visibleFrame: CGRect(x: 1600, y: 80, width: 1600, height: 815), backingScale: 2)

    /// 바닥에 펫 셋 (첫 모니터 왼쪽에 모여 있음)
    private static func setup(seed: UInt64 = 21, pets count: Int = 3, screen: ScreenArea = Sim.main,
                              others: [ScreenArea] = []) -> (PetRoster, World, [Pet]) {
        let world = Sim.world(screens: [screen] + others)
        let roster = PetRoster(planner: BehaviorPlanner(random: SeededRandomSource(seed: seed)))
        roster.skills.isEnabled = false
        roster.raid.bossLooks = { [look] }
        let pets = (0..<count).map { index -> Pet in
            let pet = roster.add(appearance: FakeAppearance(hasAction: index != 1), scale: 1.5, in: world)
            pet.position = CGPoint(x: screen.visibleFrame.minX + 200 + CGFloat(index) * 70, y: screen.visibleFrame.minY)
            pet.settle(in: world)
            return pet
        }
        run(roster, in: world, seconds: 1)
        return (roster, world, pets)
    }

    @discardableResult
    private static func run(_ roster: PetRoster, in world: World, seconds: Double,
                            until stop: (() -> Bool)? = nil) -> Double {
        var elapsed = 0.0
        while elapsed < seconds {
            roster.step(dt: Sim.dt, in: world, cursor: nil)
            elapsed += Sim.dt
            if let stop, stop() { break }
        }
        return elapsed
    }

    private static func gauge(_ check: Checker) {
        check.section("레이드: 두 줄 체력")
        var gauge = HealthGauge(maximum: 100)
        gauge.damage(30)
        check.expect(gauge.fraction == 0.7 && gauge.trailingFraction == 1, "맞으면 빨간 바는 바로 줄고 흰 띠는 그대로")
        gauge.step(0.45)
        check.expect(gauge.trailingFraction == 1, "흰 띠는 0.5초 기다림")
        gauge.step(0.1)
        gauge.step(0.1)
        check.expect(gauge.trailingFraction < 1 && gauge.trailingFraction > 0.7, "그 뒤 따라 줄어듦", "\(gauge.trailingFraction)")
        gauge.damage(10)
        let held = gauge.trailingFraction
        gauge.step(0.3)
        check.expect(gauge.trailingFraction == held, "다시 맞으면 다시 기다림")
        for _ in 0..<120 { gauge.step(1.0 / 60) }
        check.expect(abs(gauge.trailingFraction - 0.6) < 1e-9, "결국 빨간 바에 맞춰 멈춤", "\(gauge.trailingFraction)")
        gauge.damage(500)
        check.expect(gauge.isEmpty && gauge.fraction == 0, "0 밑으로는 줄지 않음")
    }

    private static func summoning(_ check: Checker) {
        check.section("레이드: 몬스터 소환")
        let (roster, world, pets) = setup()
        roster.raid.summon()
        roster.step(dt: Sim.dt, in: world, cursor: nil)
        guard let boss = roster.raid.boss else {
            check.expect(false, "소환하면 몬스터가 나옴")
            return
        }
        check.expect(abs(boss.scale - 7.5) < 0.001, "펫 크기의 5배", "\(boss.scale)")
        let outside = boss.position.x > Sim.main.visibleFrame.maxX || boss.position.x < Sim.main.visibleFrame.minX
        check.expect(outside && boss.position.y == Sim.main.visibleFrame.minY, "화면 끝 밖 바닥에서 들어옴", "\(boss.position)")
        run(roster, in: world, seconds: 12) { boss.phase == .roaming }
        check.expect(boss.phase == .roaming && Sim.main.visibleFrame.contains(CGPoint(x: boss.position.x, y: boss.position.y + 1)),
                     "걸어 들어와 화면 안에서 오감")
        check.expect(pets.allSatisfy { $0.behavior is RaidAttackBehavior || !Sim.isGrounded($0) || $0.isFrozen },
                     "한가한 펫이 모두 레이드에 낌", pets.map(\.behavior.name).joined(separator: ","))
        roster.raid.summon()
        roster.step(dt: Sim.dt, in: world, cursor: nil)
        check.expect(roster.raid.boss === boss, "이미 있으면 하나만")

        let short = ScreenArea(id: 1, name: "Short", frame: CGRect(x: 0, y: 0, width: 1200, height: 600),
                               visibleFrame: CGRect(x: 0, y: 40, width: 1200, height: 500), backingScale: 2)
        let (small, smallWorld, _) = setup(screen: short)
        small.raid.summon()
        small.step(dt: Sim.dt, in: smallWorld, cursor: nil)
        let capped = small.raid.boss.map { $0.bodyHeight } ?? 0
        check.expect(abs(capped - 500 * RaidCoordinator.maxScreenShare) < 0.001, "낮은 화면에서는 높이의 40%까지만", "\(capped)")

        let (quiet, quietWorld, _) = setup()
        quiet.isQuiet = true
        quiet.raid.summon()
        run(quiet, in: quietWorld, seconds: 0.1)
        check.expect(quiet.raid.boss == nil, "통화 중에는 나오지 않음")

        let (holder, holderWorld, holderPets) = setup(pets: 1)
        holder.announce(ScheduleNotice(topic: "t", text: "회의"))
        run(holder, in: holderWorld, seconds: 0.1)
        holder.raid.summon()
        run(holder, in: holderWorld, seconds: 1)
        check.expect(holder.raid.boss != nil && !(holderPets[0].behavior is RaidAttackBehavior), "알림을 든 펫은 끼지 않음")
    }

    private static func fighting(_ check: Checker) {
        check.section("레이드: 토벌")
        let (roster, world, pets) = setup()
        roster.raid.summon()
        var shook = false
        var lowest = 1.0
        var thrown = false
        var cheers = Set<String>()
        var swingers = Set<String>()
        run(roster, in: world, seconds: 80) {
            if let boss = roster.raid.boss {
                if boss.shakeOffset != 0 { shook = true }
                lowest = min(lowest, boss.health.fraction)
            }
            if !roster.projectiles.isEmpty { thrown = true }
            for pet in pets {
                if pet.speech?.text == RaidCoordinator.cheerText { cheers.insert(pet.id) }
                if pet.behavior is RaidAttackBehavior && pet.animation == .act { swingers.insert(pet.id) }
            }
            return roster.raid.boss == nil
        }
        check.expect(roster.raid.boss == nil && lowest == 0, "펫들이 체력을 다 깎으면 쓰러져 사라짐", "lowest \(lowest)")
        check.expect(shook, "맞을 때마다 몬스터도 멈춰 떪")
        check.expect(!swingers.isEmpty && thrown, "곁에서 휘두르고 무기도 던짐", "\(swingers) thrown \(thrown)")
        check.expect(cheers.count >= 2, "쓰러뜨리면 싸우던 펫들이 🎉", "\(cheers)")
        check.expect(roster.finding.items.contains { $0.kind.rarity == .rare }, "드문 물건 하나가 떨어짐")
        run(roster, in: world, seconds: 3)
        check.expect(pets.allSatisfy { !($0.behavior is RaidAttackBehavior) }, "끝나면 평소대로")
    }

    private static func stomping(_ check: Checker) {
        check.section("레이드: 쿵")
        let (roster, world, pets) = setup(seed: 7)
        roster.raid.summon()
        var flung = false
        run(roster, in: world, seconds: 40) {
            if pets.contains(where: { $0.speech?.text == RaidCoordinator.stompText }) { flung = true }
            return flung || roster.raid.boss == nil
        }
        check.expect(flung, "몬스터가 쿵 하면 곁의 펫이 💫 하고 튕겨 나감")
    }

    private static func leaving(_ check: Checker) {
        check.section("레이드: 시간이 다 되거나 통화")
        let (roster, world, pets) = setup(pets: 1)
        pets[0].switchTo(SleepBehavior())
        // 펫이 끼지 못하게 알림을 들림
        roster.announce(ScheduleNotice(topic: "t", text: "회의"))
        run(roster, in: world, seconds: 0.1)
        roster.raid.summon()
        let took = run(roster, in: world, seconds: RaidCoordinator.timeLimit + 30) { roster.raid.boss == nil }
        check.expect(roster.raid.boss == nil && took >= RaidCoordinator.timeLimit, "못 쓰러뜨리면 제한 시간 뒤 걸어 나감", "\(took)s")

        let (quiet, quietWorld, _) = setup()
        quiet.raid.summon()
        run(quiet, in: quietWorld, seconds: 5)
        let started = quiet.raid.boss != nil
        quiet.isQuiet = true
        let gone = run(quiet, in: quietWorld, seconds: 3) { quiet.raid.boss == nil }
        check.expect(started && quiet.raid.boss == nil && gone <= RaidBoss.quickFadeTime + 0.1, "통화가 시작되면 바로 흐려져 사라짐", "\(gone)s")
    }

    private static func clicking(_ check: Checker) {
        check.section("레이드: 클릭으로 거들기")
        // 펫 없이 몬스터만 (펫 공격이 섞이지 않게)
        let (roster, world, _) = setup(pets: 0)
        roster.raid.summon()
        run(roster, in: world, seconds: 12) { roster.raid.boss?.phase == .roaming }
        guard let boss = roster.raid.boss else {
            check.expect(false, "몬스터가 있음")
            return
        }
        let center = CGPoint(x: boss.bodyRect.midX, y: boss.bodyRect.midY)
        let before = boss.health.value
        check.expect(!roster.hasItem(at: center) && !roster.fetch(itemAt: center, in: world) && boss.health.value == before,
                     "기본은 꺼짐: 몬스터 위에서 마우스를 받지 않음")
        roster.raid.acceptsClicks = true
        roster.step(dt: Sim.dt, in: world, cursor: nil)
        check.expect(boss.takesClicks && roster.hasItem(at: center) && roster.fetch(itemAt: center, in: world)
                     && boss.health.value == before - RaidCoordinator.clickDamage, "켜면 누를 때마다 피해")
        let outside = CGPoint(x: boss.bodyRect.minX - 50, y: center.y)
        check.expect(!roster.fetch(itemAt: outside, in: world), "몸 밖을 누르면 아무 일 없음")
        let thrownBefore = boss.health.value
        check.expect(roster.raid.absorbs(center, damage: 4) && boss.health.value == thrownBefore - 4
                     && !roster.raid.absorbs(outside, damage: 4), "몸에 닿은 무기만 피해")
    }

    /// 여러 번 불러 보면 두 모니터, 양쪽 끝에서 모두 나옴
    private static func spawning(_ check: Checker) {
        check.section("레이드: 출현 위치")
        var places = Set<String>()
        for seed in UInt64(1)...16 {
            let (roster, world, _) = setup(seed: seed, others: [right])
            roster.raid.summon()
            roster.step(dt: Sim.dt, in: world, cursor: nil)
            guard let boss = roster.raid.boss, let screen = world.screens.first(where: { $0.id == boss.screenID }) else { continue }
            let fromLeft = boss.position.x < screen.visibleFrame.minX
            let fromRight = boss.position.x > screen.visibleFrame.maxX
            check.expect(fromLeft || fromRight, "\(seed): 그 모니터 끝 밖에서 들어옴", "\(boss.position)")
            places.insert("\(screen.name)-\(fromLeft ? "left" : "right")")
        }
        check.expect(places.count == 4, "모니터 둘, 양쪽 끝 네 곳에서 모두 나옴 (펫이 첫 모니터 왼쪽에 몰려 있어도)", "\(places.sorted())")
    }

    /// 종류마다 체력·속도·크기가 다르고, 소환할 때 무작위로 고름
    private static func kinds(_ check: Checker) {
        check.section("레이드: 몬스터 종류")
        var picked = Set<String>()
        for seed in UInt64(1)...16 {
            let (roster, world, _) = setup(seed: seed)
            roster.raid.bossLooks = { BossTraits.table.keys.sorted().map { NamedLook($0) } }
            roster.raid.summon()
            roster.step(dt: Sim.dt, in: world, cursor: nil)
            if let boss = roster.raid.boss { picked.insert(boss.appearance.name) }
        }
        check.expect(picked == Set(BossTraits.table.keys), "네 종류가 모두 나옴", "\(picked.sorted())")

        let (roster, world, _) = setup()
        roster.raid.bossLooks = { [NamedLook("GiantFrog")] }
        roster.raid.summon()
        roster.step(dt: Sim.dt, in: world, cursor: nil)
        let frog = BossTraits.of("GiantFrog")
        guard let boss = roster.raid.boss else {
            check.expect(false, "개구리가 나옴")
            return
        }
        let sized = abs(boss.scale - 7.5 * frog.size) < 0.001
        let healthy = abs(boss.health.maximum - 150 * frog.health) < 0.001
        check.expect(sized && healthy && boss.speed == frog.speed, "개구리는 작고 빠르며 약함 (펫 셋 기준 체력 150의 0.8배)",
                     "\(boss.scale) \(boss.speed) \(boss.health.maximum)")
        check.expect(BossTraits.of("Unknown") == .standard, "모르는 몬스터는 기본 성질")
    }

    /// 펫 여덟이 체력 400의 몬스터와 40초 싸우며 고르는 공격
    private static func attacks(_ check: Checker) {
        check.section("레이드: 공격 종류")
        let (roster, world, pets) = setup(seed: 5, pets: 8)
        roster.raid.summon()
        var seen = Set<RaidAttack>()
        var trail = false
        var rolled = false
        var onHead = false
        var flew = false
        run(roster, in: world, seconds: 40) {
            guard let boss = roster.raid.liveBoss else { return true }
            for pet in pets {
                guard let raid = pet.behavior as? RaidAttackBehavior, let attack = raid.attack else { continue }
                seen.insert(attack)
                if attack == .charge, case .trail = pet.effect { trail = true }
                if attack == .leap && pet.behavior.bodyRotation != 0 { rolled = true }
                let height = pet.position.y - boss.position.y
                if attack == .leap && height > pet.bodyHeight * 0.5 { flew = true }
                let overHead = abs(pet.position.x - boss.position.x) <= boss.bodyHalfWidth
                if attack == .stomp && overHead && pet.position.y >= boss.bodyRect.maxY - 1 { onHead = true }
            }
            return false
        }
        check.expect(seen == Set(RaidAttack.allCases), "휘두르기·제자리 치기·밟기·박치기·던지기를 모두 씀",
                     "\(seen.map(\.rawValue).sorted())")
        check.expect(flew && rolled, "제자리 치기는 뛰어올라 공중제비")
        check.expect(onHead, "밟기는 몬스터 머리 위에 내려앉음")
        check.expect(trail, "박치기 돌진은 흙먼지 꼬리")
        let tally = roster.raid.tally
        let total = tally.values.reduce(0, +)
        let throwShare = Double(tally[.throw] ?? 0) / Double(max(total, 1))
        check.expect(total >= 40 && throwShare > 0 && throwShare <= 0.2, "던지기는 드물게 (공격의 20% 이하)",
                     "\(tally[.throw] ?? 0)/\(total)")
        check.expect(pets.allSatisfy { $0.position.y >= world.screens[0].visibleFrame.minY - 1 }, "모두 바닥 위에 있음")
    }

    /// 사용자 클릭처럼 틱 밖에서 마지막 한 대를 쳐도 싸우던 펫들이 🎉
    private static func clickFinish(_ check: Checker) {
        check.section("레이드: 클릭으로 마지막 타")
        let (roster, world, pets) = setup()
        roster.raid.summon()
        roster.raid.acceptsClicks = true
        run(roster, in: world, seconds: 30) {
            roster.raid.boss?.phase == .roaming && pets.filter { $0.behavior is RaidAttackBehavior }.count >= 2
        }
        guard let boss = roster.raid.liveBoss else {
            check.expect(false, "몬스터가 살아 있음")
            return
        }
        boss.hit(boss.health.value - 1)
        let center = CGPoint(x: boss.bodyRect.midX, y: boss.bodyRect.midY)
        check.expect(roster.fetch(itemAt: center, in: world) && boss.phase == .defeated, "클릭으로 쓰러뜨림")
        var cheers = Set<String>()
        run(roster, in: world, seconds: 5) {
            for pet in pets where pet.speech?.text == RaidCoordinator.cheerText { cheers.insert(pet.id) }
            return roster.raid.boss == nil
        }
        check.expect(!cheers.isEmpty, "싸우던 펫들이 🎉", "\(cheers)")
        check.expect(roster.finding.items.contains { $0.kind.rarity == .rare }, "드문 물건 하나가 떨어짐")
    }

    /// 몬스터가 다른 모니터에 나오면 펫들이 건너가 싸움
    private static func crossing(_ check: Checker) {
        check.section("레이드: 다른 모니터의 몬스터")
        let picked = (UInt64(1)...16).lazy.compactMap { seed -> (PetRoster, World, [Pet])? in
            let setup = setup(seed: seed, others: [right])
            setup.0.raid.summon()
            setup.0.step(dt: Sim.dt, in: setup.1, cursor: nil)
            return setup.0.raid.boss?.screenID == right.id ? setup : nil
        }.first
        guard let (roster, world, pets) = picked, let boss = roster.raid.boss else {
            check.expect(false, "오른쪽 모니터에 나오는 경우가 있음")
            return
        }
        let start = boss.health.value
        run(roster, in: world, seconds: 30) { boss.health.value < start - 10 }
        let crossed = pets.filter { right.frame.contains(CGPoint(x: $0.position.x, y: $0.position.y + 1)) }
        check.expect(crossed.count >= 2, "펫들이 몬스터가 있는 모니터로 건너감", "\(crossed.map(\.id))")
        check.expect(boss.health.value < start - 10, "건너가서 몬스터를 침", "\(start) → \(boss.health.value)")
    }

    private static func schedules(_ check: Checker) {
        check.section("레이드: 일정 알림 때 몬스터")
        let now = Date(timeIntervalSince1970: 1_000_000)
        let item = ScheduleItem(id: "e1", title: "회의", start: now.addingTimeInterval(ScheduleAnnouncer.leadTime), kind: .event, isAllDay: false)
        let soon = ScheduleAnnouncer().announcements(for: [item], at: now)
        let start = ScheduleAnnouncer().announcements(for: [item], at: item.start)
        check.expect(soon.map(\.occasion) == [.soon] && start.map(\.occasion) == [.now], "일정 알림은 10분 전·시작을 구분함")

        let (off, offWorld, _) = setup(pets: 0)
        off.announce(soon[0])
        run(off, in: offWorld, seconds: 0.1)
        check.expect(off.raid.boss == nil, "기본은 꺼짐: 알림만 옴")

        let (on, onWorld, _) = setup(pets: 0)
        on.raid.summonsOnSchedules = true
        on.announce(start[0])
        on.announce(ScheduleNotice(topic: "agent:claude:1", text: "✋"))
        run(on, in: onWorld, seconds: 0.1)
        let quietForOthers = on.raid.boss == nil
        on.announce(soon[0])
        run(on, in: onWorld, seconds: 0.1)
        check.expect(quietForOthers && on.raid.boss != nil, "켜면 10분 전 알림 때만 몬스터 (시작·AI 알림은 아님)")
        check.expect(RaidCoordinator.timeLimit < ScheduleAnnouncer.leadTime, "레이드는 일정 시작 전에 끝남")
    }

    private static func drawing(_ check: Checker) {
        check.section("레이드: 그림과 체력바")
        let (roster, world, _) = setup(pets: 0)
        roster.raid.summon()
        run(roster, in: world, seconds: 12) { roster.raid.boss?.phase == .roaming }
        guard let boss = roster.raid.boss else { return }
        let composer = SceneComposer<String>(frames: { _ in nil }, bossFrames: { _ in SpriteFrame(texture: "Boss", mirrored: false) })
        guard let drawing = composer.compose([], boss: boss).boss else {
            check.expect(false, "몬스터 그림이 나옴")
            return
        }
        check.expect(drawing.rect.width == Pet.frameSide * boss.scale && drawing.frame.texture == "Boss", "펫 그림 칸을 몬스터 크기로")
        check.expect(drawing.health.rect.minY > boss.bodyRect.maxY && drawing.health.rect.width >= boss.bodyHalfWidth * 2,
                     "체력바는 머리 위, 몸 폭만큼")
        boss.hit(25)
        let bar = composer.compose([], boss: boss).boss?.health
        check.expect(bar.map { abs($0.health - 0.75) < 1e-9 && $0.trailing == 1 && $0.fill($0.health).width < $0.fill($0.trailing).width } == true,
                     "맞은 직후 빨간 바만 줄고 흰 띠가 뒤에 남음")
        check.expect(SceneComposer<String> { _ in nil }.compose([], boss: boss).boss == nil, "몬스터 그림이 없으면 그리지 않음")
    }
}

/// This object is responsible for a body-only monster look with a given skin name (to pick each kind's traits).
private final class NamedLook: PetAppearance {
    let name: String
    let body = BodyMetrics(footInset: 0, width: 24, height: 40, centerX: 24)
    let skillStyle: SkillStyle = .bigJump

    init(_ name: String) {
        self.name = name
    }

    func supports(_ kind: AnimationKind) -> Bool { true }

    func cycleDuration(of kind: AnimationKind, facing: Facing) -> TimeInterval { kind == .act ? 0.6 : 0 }
}
