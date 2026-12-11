import Foundation

/// 레이드에서 펫이 내는 공격 종류
enum RaidAttack: String, CaseIterable {
    /// 곁에서 휘두르기 (공격 그림이 없으면 들이받기)
    case swing
    /// 제자리에서 뛰어올라 공중제비하며 치기
    case leap
    /// 머리 위로 뛰어올라 떨어지며 밟기
    case stomp
    /// 물러섰다가 흙먼지를 끌며 돌진해 몸통박치기
    case charge
    /// 무기 던지기
    case `throw`
}

/// This object is responsible for one pet's part in a raid: crossing to the monster's display if needed, walking (or
/// running when far) to its own spot beside the monster on the floor, then attacking in turns, resting a moment between
/// blows. Beside the monster it mostly swings, now and then leaps up with a somersault, jumps onto the monster's head
/// to stomp it, backs off and charges with a dust trail, and only rarely throws its weapon. From a window ledge near the
/// monster it sometimes throws from there and otherwise comes down; when a wall blocks the way it throws. When the
/// monster has just fallen it waits for the cheer, otherwise it rests once the monster is gone. The pet's gear options
/// (its loadout) tilt which attack it picks and tune its speed, rests, recoil, stomp height and what it throws.
final class RaidAttackBehavior: PetBehavior {
    let name = "raiding"
    private weak var raid: RaidCoordinator?
    private enum Move {
        case approaching
        case swinging(elapsed: TimeInterval, landed: Bool)
        case throwing(elapsed: TimeInterval, thrown: Bool)
        case resting(left: TimeInterval)
        case flying(Flight)
        /// 돌진하려고 물러섬
        case backing(left: TimeInterval)
        case charging(elapsed: TimeInterval)
    }

    /// This object is responsible for one arc through the air (a leap, the jump onto the monster's head, the bounce
    /// off it, or the hop back after a charge): where it starts and lands, how high it rises and how long it takes.
    private struct Flight {
        enum Purpose {
            /// 제자리 공중제비 치기 (꼭대기에서 닿음)
            case leap
            /// 머리 위로 올라 밟기 (내려앉을 때 닿음)
            case stomp
            /// 밟고 바닥으로 튕겨 내려옴, 박치기 뒤 뒤로 튐
            case landing
        }
        let purpose: Purpose
        let from: CGPoint
        var to: CGPoint
        /// 두 점을 잇는 선보다 더 오르는 높이
        let rise: CGFloat
        let duration: TimeInterval
        var elapsed: TimeInterval = 0
        var landed = false

        var progress: Double { min(elapsed / max(duration, 0.01), 1) }

        /// 두 점을 잇는 선 위에 4 × rise × t(1 - t)만큼 더한 포물선 (식을 나눠 윈도우 타입 검사 시간 초과를 피함)
        var point: CGPoint {
            let t = CGFloat(progress)
            let x: CGFloat = from.x + (to.x - from.x) * t
            let line: CGFloat = from.y + (to.y - from.y) * t
            let arc: CGFloat = 4 * rise * t * (1 - t)
            return CGPoint(x: x, y: line + arc)
        }
    }

    private var move = Move.approaching
    private var approachTime: TimeInterval = 0
    private var usesAction = false
    private var direction: Facing?
    private var speed = PetPhysics.walkSpeed
    /// 펫마다 몬스터에서 조금씩 다른 거리에 서서 겹치지 않게 (기준 크기)
    private var spread: CGFloat = 0
    /// 창 위에서 내려가기로 했는지 (다가가기 한 번에 한 번만 정함)
    private var descends: Bool?
    /// 아직 한 번도 공격을 시작하지 않았는지 (왕관 호령이면 첫 다가가기를 뜀)
    private var firstApproach = true
    /// 장비 옵션 (레이드에 들어올 때 정함)
    private var gear = Loadout.empty

    /// 휘두르기·던지기 한 번 시간과 닿는(놓는) 순간
    static let swingTime: TimeInterval = 0.6
    static let hitAt: TimeInterval = 0.3
    static let throwTime: TimeInterval = 0.6
    static let releaseAt: TimeInterval = 0.3
    /// 곁에 붙었을 때 고르는 공격의 비율 (던지기는 드물게)
    static let attackWeights: [(attack: RaidAttack, weight: Double)] = [
        (.swing, 0.4), (.leap, 0.2), (.stomp, 0.15), (.charge, 0.15), (.throw, 0.1)
    ]
    /// 공격별 피해량 (휘두르기·던지기는 RaidCoordinator)
    static let leapDamage: ClosedRange<Double> = 3...5
    static let stompDamage: ClosedRange<Double> = 4...7
    static let chargeDamage: ClosedRange<Double> = 3...6
    /// 제자리 치기: 오르는 높이(몸 높이 배수)와 시간, 닿는 진행도
    static let leapRise: CGFloat = 1.2
    static let leapTime: TimeInterval = 0.6
    static let leapHitAt = 0.5
    /// 밟기: 머리 위로 더 오르는 높이(기준 크기)와 시간 (높을수록 조금 길게, 상한 있음)
    static let stompClearance: CGFloat = 30
    static let stompTime: ClosedRange<TimeInterval> = 0.55...1.1
    /// 밟은 뒤 튕겨 내려오는 높이(기준 크기)와 시간
    static let bounceRise: CGFloat = 40
    static let bounceTime: TimeInterval = 0.55
    /// 박치기: 물러서는 시간, 돌진 속도(전력 질주 배수), 돌진 최대 시간, 뒤로 튀는 거리·높이(기준 크기)와 시간
    static let backTime: TimeInterval = 0.45
    static let chargeSpeed: CGFloat = 2.2
    static let chargeLimit: TimeInterval = 1.2
    static let recoilDistance: CGFloat = 40
    static let recoilRise: CGFloat = 25
    static let recoilTime: TimeInterval = 0.4
    /// 창 위에서 몬스터가 가까울 때 그 자리에서 던질 확률 (아니면 내려감)
    static let ledgeThrowChance = 0.5
    /// 한 번 치고 쉬는 시간 범위
    static let restRange: ClosedRange<Double> = 0.5...1.2
    /// 이보다 오래 다가가도 닿지 못하면 그 자리에서 던짐
    static let approachLimit: TimeInterval = 10
    /// 곁에서 고르는 던지기 확률 상한 (장비 옵션으로 늘어도)
    static let maxThrowShare = 0.35
    /// 바닥이 아닌 곳(창 위)에서 이 가로 거리 안이면 던질지 정함 (기준 크기)
    static let ledgeThrowReach: CGFloat = 500
    /// 이보다 멀면 뜀 (기준 크기)
    static let runDistance: CGFloat = 200

    init(raid: RaidCoordinator) {
        self.raid = raid
    }

    /// 지금 하는 공격 (다가가기·쉬기 중이면 nil)
    var attack: RaidAttack? {
        switch move {
        case .swinging: return .swing
        case .throwing: return .throw
        case .backing, .charging: return .charge
        case .flying(let flight):
            switch flight.purpose {
            case .leap: return .leap
            case .stomp: return .stomp
            case .landing: return nil
            }
        case .approaching, .resting: return nil
        }
    }

    /// 한 번 치고 쉬는 중인지 (리본 응원 때 봄)
    var isResting: Bool {
        if case .resting = move { return true }
        return false
    }

    var animation: AnimationKind {
        switch move {
        case .approaching, .backing, .charging: return .walk
        case .swinging: return usesAction ? .act : .walk
        case .throwing: return usesAction ? .act : .idle
        case .resting: return .idle
        case .flying(let flight):
            // 닿는 순간 앞뒤로는 공격 그림
            var striking = false
            switch flight.purpose {
            case .leap: striking = abs(flight.progress - Self.leapHitAt) < 0.2
            case .stomp: striking = flight.progress > 0.75
            case .landing: break
            }
            return striking && usesAction ? .act : .airborne
        }
    }

    var animationSpeed: Double {
        switch move {
        case .approaching: return Double(speed / PetPhysics.walkSpeed)
        case .charging: return 3
        default: return 1
        }
    }

    var heading: Facing? {
        switch move {
        case .approaching, .charging: return direction
        default: return nil
        }
    }

    /// 돌진하는 동안 흙먼지 꼬리 (스킬 도약과 같은 효과)
    var effect: VisualEffect {
        if case .charging = move { return .trail(.poleVault) }
        return .none
    }

    /// 제자리 치기는 앞쪽으로 한 바퀴
    var bodyRotation: CGFloat {
        guard case .flying(let flight) = move, flight.purpose == .leap else { return 0 }
        return -(direction?.sign ?? 1) * 2 * .pi * CGFloat(flight.progress)
    }

    func begin(_ pet: Pet) {
        pet.velocity = .zero
        usesAction = pet.appearance.supports(.act)
        gear = pet.loadout
        // 이름 글자로 정해 매번 같은 펫은 같은 거리에
        spread = CGFloat(pet.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 5) * 9
    }

    func step(_ pet: Pet, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        if case .flying(let flight) = move {
            return fly(pet, flight, in: world, context: context, dt: dt)
        }
        guard pet.followSupport(in: world) else { return AirborneBehavior.falling(then: self) }
        guard let raid else { return context.planner.rest() }
        guard let boss = raid.liveBoss else {
            // 막 쓰러졌으면 축하할 때까지 그 자리에서 기다림
            return raid.awaitsCheer ? nil : context.planner.rest()
        }
        let target = CGPoint(x: boss.bodyRect.midX, y: boss.bodyRect.midY)
        switch move {
        case .resting(let left):
            move = left - dt > 0 ? .resting(left: left - dt) : .approaching
        case .swinging(let elapsed, let landed):
            let now = elapsed + dt
            var hit = landed
            if !landed && now >= Self.hitAt {
                hit = true
                raid.strike(from: pet, damage: Self.roll(RaidCoordinator.meleeDamage, context))
            }
            move = now >= Self.swingTime ? rest(context) : .swinging(elapsed: now, landed: hit)
        case .throwing(let elapsed, let thrown):
            let now = elapsed + dt
            var released = thrown
            if !thrown && now >= Self.releaseAt {
                released = true
                pet.facing = target.x >= pet.position.x ? .east : .west
                pet.hurl(gear.projectile(instead: pet.appearance.skillStyle.projectile), at: target)
            }
            move = now >= Self.throwTime ? rest(context) : .throwing(elapsed: now, thrown: released)
        case .backing(let left):
            return back(pet, from: boss, left: left, in: world, dt: dt)
        case .charging(let elapsed):
            return charge(pet, at: boss, elapsed: elapsed, in: world, context: context, dt: dt)
        case .approaching:
            return approach(pet, boss: boss, in: world, context: context, dt: dt)
        case .flying:
            break
        }
        return nil
    }

    /// 쉬는 시간: 장비 옵션과 모두에게 거는 효과(왕관)를 곱함
    private func rest(_ context: PetContext) -> Move {
        .resting(left: Self.roll(Self.restRange, context) * gear.restPace * (raid?.aura.restPace ?? 1))
    }

    private static func roll(_ range: ClosedRange<Double>, _ context: PetContext) -> Double {
        context.planner.uniform(range.lowerBound, range.upperBound)
    }

    // MARK: - Choosing

    /// 곁에 붙었을 때 공격을 비율대로 고름
    private func pickAttack(_ context: PetContext) -> RaidAttack {
        let weights = Self.weights(for: gear)
        let total = weights.reduce(0) { $0 + $1.weight }
        var roll = context.planner.uniform(0, total)
        for entry in weights {
            roll -= entry.weight
            if roll < 0 { return entry.attack }
        }
        return .swing
    }

    /// 장비 옵션을 곱한 공격 비중. 던지기는 전체의 maxThrowShare를 넘지 않게 줄임 (모자가 없으면 기본 비중 그대로)
    static func weights(for gear: Loadout) -> [(attack: RaidAttack, weight: Double)] {
        var weights = attackWeights.map { (attack: $0.attack, weight: $0.weight * gear.raidWeight($0.attack)) }
        let others = weights.filter { $0.attack != .throw }.reduce(0) { $0 + $1.weight }
        if let index = weights.firstIndex(where: { $0.attack == .throw }) {
            let cap = others * maxThrowShare / (1 - maxThrowShare)
            if weights[index].weight > cap { weights[index].weight = cap }
        }
        return weights
    }

    private func start(_ attack: RaidAttack, _ pet: Pet, boss: RaidBoss, in world: World) {
        firstApproach = false
        pet.facing = boss.position.x >= pet.position.x ? .east : .west
        direction = pet.facing
        approachTime = 0
        descends = nil
        raid?.record(attack)
        switch attack {
        case .swing:
            move = .swinging(elapsed: 0, landed: false)
        case .throw:
            move = .throwing(elapsed: 0, thrown: false)
        case .leap:
            let rise = pet.bodyHeight * Self.leapRise
            takeOff(pet, Flight(purpose: .leap, from: pet.position, to: pet.position, rise: rise, duration: Self.leapTime))
        case .stomp:
            let head = CGPoint(x: boss.position.x, y: boss.bodyRect.maxY)
            let climb = max(head.y - pet.position.y, 0)
            let rise = climb * 0.5 + (Self.stompClearance + gear.stompLift) * pet.motionScale
            let time = min(max(Self.stompTime.lowerBound + Double(climb) / 900, Self.stompTime.lowerBound), Self.stompTime.upperBound)
            takeOff(pet, Flight(purpose: .stomp, from: pet.position, to: head, rise: rise, duration: time))
        case .charge:
            move = .backing(left: Self.backTime)
        }
        pet.restartAnimation()
    }

    private func takeOff(_ pet: Pet, _ flight: Flight) {
        pet.support = nil
        pet.velocity = .zero
        move = .flying(flight)
    }

    // MARK: - Flying

    private func fly(_ pet: Pet, _ current: Flight, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        var flight = current
        flight.elapsed += dt
        switch flight.purpose {
        case .leap:
            if !flight.landed && flight.progress >= Self.leapHitAt {
                flight.landed = true
                raid?.strike(from: pet, damage: Self.roll(Self.leapDamage, context))
            }
        case .stomp:
            guard let boss = raid?.liveBoss else {
                // 오르는 사이 몬스터가 사라지면 바닥으로 내려옴
                pet.position = flight.point
                move = .flying(landing(from: pet.position, toward: flight.from.x, on: flight.from.y))
                return nil
            }
            // 몬스터가 오가면 머리를 따라감
            flight.to = CGPoint(x: boss.position.x, y: boss.bodyRect.maxY)
            if flight.progress >= 1 {
                pet.position = flight.to
                raid?.strike(from: pet, damage: Self.roll(Self.stompDamage, context))
                let side: CGFloat = flight.from.x < boss.position.x ? -1 : 1
                let landX = boss.position.x + side * (boss.bodyHalfWidth + pet.bodyHalfWidth + spread * pet.motionScale)
                move = .flying(landing(from: pet.position, toward: clamped(landX, pet, in: world), on: boss.position.y,
                                       rise: Self.bounceRise * pet.motionScale, time: Self.bounceTime))
                return nil
            }
        case .landing:
            break
        }
        pet.position = flight.point
        guard flight.progress >= 1 else {
            move = .flying(flight)
            return nil
        }
        pet.position = flight.to
        move = rest(context)
        if !pet.settle(in: world) {
            move = .approaching
            return AirborneBehavior.falling(then: self)
        }
        return nil
    }

    /// 바닥(그 높이)의 그 가로 위치로 내려오는 짧은 포물선
    private func landing(from point: CGPoint, toward x: CGFloat, on floorY: CGFloat,
                         rise: CGFloat = 0, time: TimeInterval = 0.4) -> Flight {
        Flight(purpose: .landing, from: point, to: CGPoint(x: x, y: floorY), rise: rise, duration: time)
    }

    /// 펫이 그 모니터 바닥 안에 서도록 가로 위치를 줄임
    private func clamped(_ x: CGFloat, _ pet: Pet, in world: World) -> CGFloat {
        guard let screen = world.screen(containing: CGPoint(x: pet.position.x, y: pet.position.y + 1))
                ?? raid?.liveBoss.flatMap({ boss in world.screens.first { $0.id == boss.screenID } }) else { return x }
        let margin = pet.bodyHalfWidth + 6
        return min(max(x, screen.visibleFrame.minX + margin), screen.visibleFrame.maxX - margin)
    }

    // MARK: - Charging

    /// 몬스터 반대쪽으로 물러섬. 막히면 바로 돌진
    private func back(_ pet: Pet, from boss: RaidBoss, left: TimeInterval, in world: World, dt: TimeInterval) -> PetBehavior? {
        let away: Facing = pet.position.x < boss.position.x ? .west : .east
        let stepX = away.sign * PetPhysics.walkSpeed * 1.2 * pet.motionScale * CGFloat(dt)
        if left - dt <= 0 || !stride(pet, by: stepX, in: world) {
            pet.facing = away == .west ? .east : .west
            direction = pet.facing
            move = .charging(elapsed: 0)
            return nil
        }
        // 물러서는 동안에도 몬스터를 봄
        pet.facing = away == .west ? .east : .west
        move = .backing(left: left - dt)
        return nil
    }

    /// 몬스터 쪽으로 빠르게 돌진. 몸이 닿으면 박치기 후 뒤로 튐
    private func charge(_ pet: Pet, at boss: RaidBoss, elapsed: TimeInterval, in world: World, context: PetContext,
                        dt: TimeInterval) -> PetBehavior? {
        let toward: Facing = boss.position.x >= pet.position.x ? .east : .west
        pet.facing = toward
        direction = toward
        let reach = boss.bodyHalfWidth * 0.8 + pet.bodyHalfWidth * 0.5
        if abs(boss.position.x - pet.position.x) <= reach {
            raid?.strike(from: pet, damage: Self.roll(Self.chargeDamage, context))
            let backX = clamped(pet.position.x - toward.sign * Self.recoilDistance * gear.recoilPace * pet.motionScale, pet, in: world)
            pet.support = nil
            move = .flying(landing(from: pet.position, toward: backX, on: pet.position.y,
                                   rise: Self.recoilRise * pet.motionScale, time: Self.recoilTime))
            return nil
        }
        let stepX = toward.sign * Self.chargeSpeed * PetPhysics.sprintSpeed * pet.motionScale * CGFloat(dt)
        if elapsed + dt > Self.chargeLimit || !stride(pet, by: stepX, in: world) {
            move = rest(context)
            return nil
        }
        move = .charging(elapsed: elapsed + dt)
        return nil
    }

    /// 바닥 위로 옆걸음. 화면 끝·벽·발판 끝이면 움직이지 않고 false
    private func stride(_ pet: Pet, by stepX: CGFloat, in world: World) -> Bool {
        let sign: CGFloat = stepX >= 0 ? 1 : -1
        let frontNow = pet.position.x + sign * pet.bodyHalfWidth
        let frontNext = frontNow + stepX
        guard world.contains(CGPoint(x: frontNext, y: pet.position.y + 1)),
              world.wall(hitMovingEast: sign > 0, from: frontNow, to: frontNext,
                         bottom: pet.position.y, top: pet.position.y + pet.bodyHeight) == nil,
              world.ledge(atX: pet.position.x + stepX, nearY: pet.position.y, tolerance: 3, margin: pet.bodyHalfWidth * 0.6) != nil
        else { return false }
        pet.position.x += stepX
        return pet.settle(in: world)
    }

    // MARK: - Approaching

    private func approach(_ pet: Pet, boss: RaidBoss, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        // 다른 모니터에 있으면 몬스터 곁 바닥으로 건너감
        if let hop = crossing(pet, to: boss, in: world) { return hop }
        approachTime += dt
        let k = pet.motionScale
        let onBossFloor = abs(pet.position.y - boss.position.y) <= 3
        if !onBossFloor && abs(boss.position.x - pet.position.x) <= Self.ledgeThrowReach * k && descends == nil {
            descends = !context.planner.chance(Self.ledgeThrowChance)
        }
        if approachTime > Self.approachLimit || (!onBossFloor && descends == false) {
            start(.throw, pet, boss: boss, in: world)
            return nil
        }
        let side: CGFloat = pet.position.x < boss.position.x ? -1 : 1
        let standX = boss.position.x + side * (boss.bodyHalfWidth * 0.7 + pet.bodyHalfWidth + spread * k)
        let gap = standX - pet.position.x
        if onBossFloor && abs(gap) <= max(4 * k, 3) {
            start(pickAttack(context), pet, boss: boss, in: world)
            return nil
        }
        pet.facing = gap > 0 ? .east : .west
        direction = pet.facing
        let rallied = firstApproach && raid?.aura.rallies == true
        speed = (abs(gap) > Self.runDistance * k || rallied ? PetPhysics.sprintSpeed : PetPhysics.walkSpeed * 1.2) * gear.approachPace
        let sign = pet.facing.sign
        let step = speed * k * CGFloat(dt)
        let nextX = pet.position.x + sign * (onBossFloor ? min(step, abs(gap)) : step)
        let frontNow = pet.position.x + sign * pet.bodyHalfWidth
        let frontNext = nextX + sign * pet.bodyHalfWidth
        guard world.contains(CGPoint(x: frontNext, y: pet.position.y + 1)),
              world.wall(hitMovingEast: sign > 0, from: frontNow, to: frontNext,
                         bottom: pet.position.y, top: pet.position.y + pet.bodyHeight) == nil else {
            start(.throw, pet, boss: boss, in: world)
            return nil
        }
        pet.position.x = nextX
        if !pet.settle(in: world) {
            // 발판 끝에서 내려가 착지한 뒤 다시 다가감
            return AirborneBehavior.falling(drift: sign * speed * k * 0.5, then: self)
        }
        return nil
    }

    /// 몬스터와 다른 모니터에 있으면 그 모니터 바닥(몬스터 곁, 화면 가운데 쪽)으로 건너가는 동작
    private func crossing(_ pet: Pet, to boss: RaidBoss, in world: World) -> PetBehavior? {
        guard let screen = world.screens.first(where: { $0.id == boss.screenID }),
              world.screen(containing: CGPoint(x: pet.position.x, y: pet.position.y + 1))?.id != screen.id else { return nil }
        let inward: CGFloat = boss.position.x < screen.visibleFrame.midX ? 1 : -1
        let x = boss.position.x + inward * (boss.bodyHalfWidth + pet.bodyHalfWidth + (40 + spread) * pet.motionScale)
        guard let arrival = ScreenHopPlanner.arrival(for: pet, on: screen, nearX: x, in: world) else { return nil }
        raid?.onEvent?("🌀 [\(pet.id)] crossing to the monster on \(screen.name)")
        return ScreenHopBehavior(windowID: nil, arrival: arrival, style: pet.appearance.skillStyle,
                                 hasActionFrames: pet.appearance.supports(.act))
    }

    func poked(_ pet: Pet, streak: Int) -> PetBehavior? {
        if case .flying = move { return nil }
        return GroundReaction.poked(pet, streak: streak)
    }

    func announcing(_ pet: Pet, for duration: TimeInterval) -> PetBehavior? {
        if case .flying = move { return nil }
        return GroundReaction.announcing(pet, for: duration)
    }
}
