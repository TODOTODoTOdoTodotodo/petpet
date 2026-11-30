import Foundation

/// This object is responsible for a raid: bringing a monster about five times a pet's size (never taller than 40% of
/// the display) onto the floor of the display the user is on when summoned, sending every free resident pet at it,
/// applying the pets' blows, thrown weapons and (only when the user turned it on) the user's clicks to its health,
/// flinging nearby pets when it stomps, cheering and dropping a rare item when it falls, and sending it away after
/// 90 seconds or at once when a call starts. Nothing starts during a call. When turned on, a schedule's 10-minutes-before
/// notice also summons one, so the fight is over well before the event starts.
final class RaidCoordinator {
    /// 몬스터 모습 (없으면 소환하지 않음)
    var bossLook: (() -> PetAppearance?)?
    /// 사용자가 몬스터를 눌러 거들 수 있는지 (켜면 몬스터 위에서는 마우스를 받음)
    var acceptsClicks = false
    /// 일정 10분 전 알림 때 몬스터를 부를지 (메뉴, 기본 꺼짐, 일정 말풍선이 있는 맥만)
    var summonsOnSchedules = false
    var onEvent: ((String) -> Void)?
    private(set) var boss: RaidBoss?
    private var summonRequested = false
    private var elapsed: TimeInterval = 0
    private var hasCelebrated = false

    /// 레이드 결과
    enum Outcome: Equatable {
        /// 쓰러뜨림 (몬스터가 있던 모니터)
        case won(screenID: UInt32)
        /// 시간이 다 되거나 통화로 물러남
        case ended
    }

    /// 몬스터 크기 (펫 크기 배수)와 화면 높이 대비 상한
    static let sizeFactor: CGFloat = 5
    static let maxScreenShare: CGFloat = 0.4
    /// 체력: 기본 펫 한 마리당 50, 100~400 (펫 수와 상관없이 30초 안팎 싸우도록)
    static let healthPerPet: Double = 50
    static let healthRange: ClosedRange<Double> = 100...400
    /// 이 시간 안에 쓰러뜨리지 못하면 떠남
    static let timeLimit: TimeInterval = 90
    /// 피해량: 펫 공격, 던진 무기, 사용자 클릭
    static let meleeDamage: ClosedRange<Double> = 2...4
    static let throwDamage: ClosedRange<Double> = 1...3
    static let clickDamage: Double = 2
    static let cheerText = "🎉"
    /// 기본 몬스터 스킨 이름 (Assets/Bosses)
    static let bossName = "DemonCyclop"
    static let stompText = Chatter.dizzy

    var isActive: Bool { boss != nil }
    /// 맞을 수 있는 몬스터
    var liveBoss: RaidBoss? { boss?.isAlive == true ? boss : nil }

    /// 메뉴 "몬스터 소환": 다음 틱에 내보냄 (이미 있거나 통화 중이면 무시)
    func summon() {
        summonRequested = true
    }

    /// 알림이 들어옴: 켜 두었고 일정 10분 전 알림이면 몬스터를 부름 (시작·할 일·AI 알림·다시 띄운 알림은 아님)
    func heard(_ notice: ScheduleNotice) {
        guard summonsOnSchedules, notice.occasion == .soon else { return }
        onEvent?("📅 schedule alert summons a monster")
        summon()
    }

    /// screenID: 사용자가 보고 있는 모니터 (없으면 첫 모니터)
    func step(dt: TimeInterval, pets: [Pet], world: World, planner: BehaviorPlanner, quiet: Bool, screenID: UInt32?) -> Outcome? {
        if summonRequested {
            summonRequested = false
            spawn(pets: pets, world: world, planner: planner, quiet: quiet, screenID: screenID)
        }
        guard let boss else { return nil }
        boss.takesClicks = acceptsClicks
        elapsed += dt
        if quiet {
            boss.leave(quickly: true)
        } else if elapsed >= Self.timeLimit {
            boss.leave(quickly: false)
        }
        if let stomp = boss.step(dt: dt, in: world) {
            knock(pets, by: stomp, of: boss, planner: planner)
        }
        var outcome: Outcome?
        if boss.phase == .defeated && !hasCelebrated {
            hasCelebrated = true
            cheer(pets)
            outcome = .won(screenID: boss.screenID)
            onEvent?("🏆 monster defeated in \(Int(elapsed))s")
        }
        if boss.isGone {
            self.boss = nil
            if !hasCelebrated { onEvent?("👋 monster left after \(Int(elapsed))s, health \(Int(boss.health.value))") }
            return outcome ?? .ended
        }
        if boss.isAlive && !quiet { enlist(pets) }
        return outcome
    }

    // MARK: - Hits

    /// 펫의 공격이 닿음: 몬스터는 멈춰 떨고 체력이 줄며, 때린 펫도 잠깐 멈춤. 맞힐 몬스터가 없으면 false
    @discardableResult
    func strike(from pet: Pet, damage: Double) -> Bool {
        guard let boss = liveBoss, boss.hit(damage) else { return false }
        pet.landedHit()
        return true
    }

    /// 던진 무기가 그 자리에 닿음: 몬스터 몸 위면 피해. 맞혔으면 true
    func absorbs(_ point: CGPoint, damage: Double) -> Bool {
        guard let boss = liveBoss, boss.bodyRect.insetBy(dx: -4, dy: -4).contains(point) else { return false }
        return boss.hit(damage)
    }

    /// 그 점을 누르면 몬스터를 거드는지 (켰을 때, 몬스터 몸 위)
    func catchesClick(at point: CGPoint) -> Bool {
        guard let boss = liveBoss else { return false }
        return acceptsClicks && boss.bodyRect.contains(point)
    }

    /// 사용자가 몬스터를 누름. 거들었으면 true
    func click(at point: CGPoint) -> Bool {
        guard catchesClick(at: point), let boss = liveBoss else { return false }
        return boss.hit(Self.clickDamage)
    }

    // MARK: - Steps

    private func spawn(pets: [Pet], world: World, planner: BehaviorPlanner, quiet: Bool, screenID: UInt32?) {
        guard boss == nil else { return }
        guard !quiet else {
            onEvent?("🤫 monster not summoned during a call")
            return
        }
        guard let look = bossLook?(),
              let screen = screenID.flatMap({ id in world.screens.first { $0.id == id } }) ?? world.screens.first else { return }
        let petScale = pets.first { $0.role == .resident }?.scale ?? 1.5
        let scale = min(petScale * Self.sizeFactor, screen.visibleFrame.height * Self.maxScreenShare / max(look.body.height, 1))
        // 펫이 적은 쪽 끝에서 들어옴
        let nearby = pets.filter { screen.frame.contains(CGPoint(x: $0.position.x, y: $0.position.y + 1)) }
        let middle = nearby.isEmpty ? screen.frame.midX : nearby.map(\.position.x).reduce(0, +) / CGFloat(nearby.count)
        let side: Facing = middle < screen.visibleFrame.midX ? .east : .west
        let residents = Double(pets.filter { $0.role == .resident }.count)
        let health = min(max(residents * Self.healthPerPet, Self.healthRange.lowerBound), Self.healthRange.upperBound)
        boss = RaidBoss(appearance: look, scale: scale, screen: screen, from: side, health: health) {
            planner.uniform(0, 1)
        }
        elapsed = 0
        hasCelebrated = false
        onEvent?("👹 monster summoned on \(screen.name) from the \(side == .west ? "left" : "right"), scale \(String(format: "%.1f", scale))")
    }

    /// 한가한 기본 펫을 레이드에 보냄. 자던 펫은 깨어 ❗
    private func enlist(_ pets: [Pet]) {
        for pet in pets where Self.canJoin(pet) {
            if pet.behavior is SleepBehavior { pet.say(Chatter.surprised, for: 0.8) }
            pet.switchTo(RaidAttackBehavior(raid: self))
        }
    }

    /// 레이드에 낄 수 있는 펫: 기본 펫, 땅 위, 알림을 들지 않음, 쉬거나 걷거나 자는 중
    static func canJoin(_ pet: Pet) -> Bool {
        guard pet.role == .resident, pet.support != nil, !pet.isDragged, !pet.isShowingNotice else { return false }
        let behavior = pet.behavior
        return behavior is IdleBehavior || behavior is WalkBehavior || behavior is SleepBehavior || behavior.isAtLeisure
    }

    /// 쿵: 몬스터 곁 바닥의 펫이 💫 하고 바깥으로 튕겨 나감
    private func knock(_ pets: [Pet], by stomp: RaidBoss.Stomp, of boss: RaidBoss, planner: BehaviorPlanner) {
        var flung: [String] = []
        for pet in pets where pet.support != nil && !pet.isDragged && abs(pet.position.y - boss.position.y) <= 4
            && abs(pet.position.x - stomp.x) <= stomp.reach + pet.bodyHalfWidth {
            let away: CGFloat = pet.position.x < stomp.x ? -1 : 1
            let k = pet.motionScale
            pet.say(Self.stompText, for: 1.0)
            pet.switchTo(AirborneBehavior.flung(CGVector(dx: away * CGFloat(planner.uniform(160, 240)) * k,
                                                         dy: PetPhysics.jumpSpeed * 0.55 * k)))
            flung.append(pet.id)
        }
        onEvent?("💥 monster stomp" + (flung.isEmpty ? "" : ": \(flung.joined(separator: ", ")) flung"))
    }

    /// 이김: 싸우던 펫들이 🎉 하고 깡충
    private func cheer(_ pets: [Pet]) {
        for pet in pets where pet.behavior is RaidAttackBehavior {
            pet.say(Self.cheerText, for: 2.0)
            pet.note(.wonDuel)
            pet.switchTo(AirborneBehavior.hop(name: "cheering", motionScale: pet.motionScale))
        }
    }
}
