import Foundation

/// This object is responsible for a raid: bringing a monster of a random kind, about five times a pet's size (never
/// taller than 40% of its display), in from a random side of a random display's floor, sending every free resident pet
/// at it (pets on other displays cross over), applying the pets' blows, leaps, stomps, charges, thrown weapons and
/// (only when the user turned it on) the user's clicks to its health, flinging nearby pets when it stomps, cheering
/// and dropping a rare item when it falls (however the last blow landed), and sending it away after 90 seconds or at
/// once when a call starts. Nothing starts during a call. When turned on, a schedule's 10-minutes-before notice also
/// summons one, so the fight is over well before the event starts. It also gathers the fighters' party-wide gear
/// effects (a calmer, slower monster; shorter rests and a 📣 rally) and passes a ribbon-wearer's ♪ cheer on as one stronger blow.
final class RaidCoordinator {
    /// 고를 수 있는 몬스터 모습들 (비면 소환하지 않음)
    var bossLooks: (() -> [PetAppearance])?
    /// 사용자가 몬스터를 눌러 거들 수 있는지 (켜면 몬스터 위에서는 마우스를 받음)
    var acceptsClicks = false
    /// 일정 10분 전 알림 때 몬스터를 부를지 (메뉴, 기본 꺼짐, 일정 말풍선이 있는 맥만)
    var summonsOnSchedules = false
    var onEvent: ((String) -> Void)?
    private(set) var boss: RaidBoss?
    private var summonRequested = false
    private var elapsed: TimeInterval = 0
    private var hasCelebrated = false
    /// 이번 레이드에서 펫들이 낸 공격 종류별 횟수 (끝날 때 기록)
    private(set) var tally: [RaidAttack: Int] = [:]
    /// 싸우는 펫들의 모자 옵션이 모두에게 거는 효과 (틱마다 다시 모음)
    private(set) var aura = RaidAura.none
    /// 이번 레이드에서 왕관 호령을 했는지
    private var hasRallied = false
    /// 몬스터를 쓰러뜨린 펫 (마을 돌을 나를 펫)
    private(set) var finisherID: String?
    /// 응원받은 펫 → 다음 한 번 더할 피해 (리본)
    private var boosts: [String: Double] = [:]
    /// 응원한 펫 → 마지막 응원 시각 (레이드 경과 시간)
    private var lastCheers: [String: TimeInterval] = [:]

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
    /// 피해량: 휘두르기, 던진 무기, 사용자 클릭
    static let meleeDamage: ClosedRange<Double> = 2...4
    static let throwDamage: ClosedRange<Double> = 1...3
    static let clickDamage: Double = 2
    static let cheerText = "🎉"
    static let stompText = Chatter.dizzy
    /// 펫의 공격이 닿을 때 때린 펫이 외침
    static let hitText = SparBehavior.hitText
    /// 왕관 호령, 리본 응원 말풍선과 응원 피해
    static let rallyText = "📣"
    static let cheerNote = "♪"
    static let cheerBoost: Double = 1

    var isActive: Bool { boss != nil }
    /// 맞을 수 있는 몬스터
    var liveBoss: RaidBoss? { boss?.isAlive == true ? boss : nil }
    /// 방금 쓰러졌지만 아직 축하 전 (틱 밖에서 클릭으로 쓰러뜨린 경우 펫들이 쉬러 가지 않고 기다림)
    var awaitsCheer: Bool { boss?.phase == .defeated && !hasCelebrated }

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

    func step(dt: TimeInterval, pets: [Pet], world: World, planner: BehaviorPlanner, quiet: Bool) -> Outcome? {
        if summonRequested {
            summonRequested = false
            spawn(pets: pets, world: world, planner: planner, quiet: quiet)
        }
        guard let boss else { return nil }
        boss.takesClicks = acceptsClicks
        elapsed += dt
        if quiet {
            boss.leave(quickly: true)
        } else if elapsed >= Self.timeLimit {
            boss.leave(quickly: false)
        }
        gear(pets, boss: boss)
        if let stomp = boss.step(dt: dt, in: world) {
            knock(pets, by: stomp, of: boss, planner: planner)
        }
        var outcome: Outcome?
        if boss.phase == .defeated && !hasCelebrated {
            hasCelebrated = true
            cheer(pets)
            outcome = .won(screenID: boss.screenID)
            onEvent?("🏆 monster defeated in \(Int(elapsed))s, attacks \(tallyText)")
        }
        if boss.isGone {
            self.boss = nil
            if !hasCelebrated {
                onEvent?("👋 monster left after \(Int(elapsed))s, health \(Int(boss.health.value)), attacks \(tallyText)")
            }
            return outcome ?? .ended
        }
        if boss.isAlive && !quiet { enlist(pets) }
        return outcome
    }

    // MARK: - Hits

    /// 펫의 공격이 닿음: 몬스터는 멈춰 떨고 체력이 줄며, 때린 펫도 잠깐 멈추고 💥. 맞힐 몬스터가 없으면 false
    @discardableResult
    func strike(from pet: Pet, damage: Double) -> Bool {
        guard let boss = liveBoss, boss.hit(damage + takeBoost(for: pet.id)) else { return false }
        if boss.phase == .defeated { finisherID = pet.id }
        pet.landedHit()
        pet.say(Self.hitText, for: 0.5)
        return true
    }

    /// 펫이 공격을 시작함 (종류별 횟수만 셈)
    func record(_ attack: RaidAttack) {
        tally[attack, default: 0] += 1
    }

    private var tallyText: String {
        RaidAttack.allCases.map { "\($0.rawValue) \(tally[$0] ?? 0)" }.joined(separator: ", ")
    }

    /// 던진 무기가 그 자리에 닿음: 몬스터 몸 위면 피해(던진 펫이 응원받았으면 더함). 맞혔으면 true
    func absorbs(_ point: CGPoint, damage: Double, from throwerID: String? = nil) -> Bool {
        guard let boss = liveBoss, boss.bodyRect.insetBy(dx: -4, dy: -4).contains(point) else { return false }
        guard boss.hit(damage + (throwerID.map(takeBoost) ?? 0)) else { return false }
        if boss.phase == .defeated { finisherID = throwerID }
        return true
    }

    /// 응원받은 피해를 한 번 쓰고 지움
    private func takeBoost(for petID: String) -> Double {
        boosts.removeValue(forKey: petID) ?? 0
    }

    /// 응원받아 다음 한 번 더할 피해 (검사용)
    func boost(of petID: String) -> Double {
        boosts[petID] ?? 0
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

    private func spawn(pets: [Pet], world: World, planner: BehaviorPlanner, quiet: Bool) {
        guard boss == nil else { return }
        guard !quiet else {
            onEvent?("🤫 monster not summoned during a call")
            return
        }
        finisherID = nil
        // 종류, 모니터, 들어오는 쪽 모두 무작위
        guard let look = Self.pick(bossLooks?() ?? [], planner: planner),
              let screen = Self.pick(world.screens, planner: planner) else { return }
        let side: Facing = planner.chance(0.5) ? .west : .east
        let traits = BossTraits.of(look.name)
        let petScale = pets.first { $0.role == .resident }?.scale ?? 1.5
        let scale = min(petScale * Self.sizeFactor * traits.size,
                        screen.visibleFrame.height * Self.maxScreenShare / max(look.body.height, 1))
        let residents = Double(pets.filter { $0.role == .resident }.count)
        let health = min(max(residents * Self.healthPerPet, Self.healthRange.lowerBound), Self.healthRange.upperBound) * traits.health
        boss = RaidBoss(appearance: look, scale: scale, screen: screen, from: side, health: health, speed: traits.speed) {
            planner.uniform(0, 1)
        }
        elapsed = 0
        hasCelebrated = false
        tally = [:]
        aura = .none
        hasRallied = false
        boosts = [:]
        lastCheers = [:]
        onEvent?("👹 \(look.name) summoned on \(screen.name) from the \(side == .west ? "left" : "right"), "
                 + "scale \(String(format: "%.1f", scale)), health \(Int(health))")
    }

    /// 목록에서 하나를 고름 (하나뿐이면 난수를 쓰지 않음)
    private static func pick<Element>(_ list: [Element], planner: BehaviorPlanner) -> Element? {
        guard list.count > 1 else { return list.first }
        return list[min(Int(planner.uniform(0, Double(list.count))), list.count - 1)]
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

    // MARK: - Gear

    /// 싸우는 펫들의 모자 옵션: 모두에게 거는 효과를 모아 몬스터 걸음에 반영하고, 왕관 호령(한 번)과 리본 응원을 함
    private func gear(_ pets: [Pet], boss: RaidBoss) {
        let fighters = pets.filter { $0.behavior is RaidAttackBehavior }
        var next = RaidAura.none
        fighters.forEach { $0.loadout.shape(&next) }
        aura = next
        boss.pace = aura.bossPace
        if aura.rallies && !hasRallied, let leader = fighters.first(where: { $0.loadout.leadsTrain }) {
            hasRallied = true
            leader.say(Self.rallyText, for: 1.2)
            onEvent?("\(Self.rallyText) [\(leader.id)] rallies")
        }
        for pet in fighters {
            guard let interval = pet.loadout.cheerInterval, (pet.behavior as? RaidAttackBehavior)?.isResting == true,
                  elapsed - (lastCheers[pet.id] ?? -.infinity) >= interval else { continue }
            let friends = fighters.filter { $0 !== pet && boosts[$0.id] == nil }
            guard let friend = friends.min(by: { abs($0.position.x - pet.position.x) < abs($1.position.x - pet.position.x) })
            else { continue }
            lastCheers[pet.id] = elapsed
            boosts[friend.id] = Self.cheerBoost
            pet.say(Self.cheerNote, for: 0.8)
            onEvent?("\(Self.cheerNote) [\(pet.id)] cheers \(friend.id)")
        }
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
