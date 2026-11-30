import Foundation

/// This object is responsible for checking raids: the two-layer health gauge (red at once, white after 0.5s), summoning
/// a monster about five times a pet's size (capped by the display height) from the side with fewer pets, free pets joining
/// and wearing it down with blows and thrown weapons until it falls (cheers and a rare item), stomps flinging nearby pets,
/// leaving after the time limit or at once during a call, clicks only when turned on, and the scene drawing with its bar.
enum RaidChecks {
    static func run(_ check: Checker) {
        gauge(check)
        summoning(check)
        fighting(check)
        stomping(check)
        leaving(check)
        clicking(check)
        drawing(check)
        schedules(check)
    }

    private static let look = FakeAppearance(hasAction: true)

    /// 바닥에 펫 셋 (왼쪽에 모여 있음)
    private static func setup(seed: UInt64 = 21, pets count: Int = 3, screen: ScreenArea = Sim.main) -> (PetRoster, World, [Pet]) {
        let world = Sim.world(screens: [screen])
        let roster = PetRoster(planner: BehaviorPlanner(random: SeededRandomSource(seed: seed)))
        roster.skills.isEnabled = false
        roster.raid.bossLook = { look }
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
        check.expect(boss.position.x > Sim.main.visibleFrame.maxX && boss.position.y == Sim.main.visibleFrame.minY,
                     "펫이 적은 쪽(오른쪽) 화면 밖 바닥에서 들어옴", "\(boss.position)")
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
