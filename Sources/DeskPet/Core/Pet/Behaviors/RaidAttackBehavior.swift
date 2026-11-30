import Foundation

/// This object is responsible for one pet's part in a raid: walking (or running when far) to its own spot beside the
/// monster on the floor, then taking turns swinging its attack (a lunge without attack frames) and now and then
/// throwing its weapon, resting a moment between blows. From a window ledge near the monster, or when a wall blocks
/// the way, it throws from where it is. It rests once the monster is gone.
final class RaidAttackBehavior: PetBehavior {
    let name = "raiding"
    private weak var raid: RaidCoordinator?
    private enum Move {
        case approaching
        case swinging(elapsed: TimeInterval, landed: Bool)
        case throwing(elapsed: TimeInterval, thrown: Bool)
        case resting(left: TimeInterval)
    }
    private var move = Move.approaching
    private var approachTime: TimeInterval = 0
    private var usesAction = false
    private var direction: Facing?
    private var speed = PetPhysics.walkSpeed
    /// 펫마다 몬스터에서 조금씩 다른 거리에 서서 겹치지 않게 (기준 크기)
    private var spread: CGFloat = 0

    /// 휘두르기·던지기 한 번 시간과 닿는(놓는) 순간
    static let swingTime: TimeInterval = 0.6
    static let hitAt: TimeInterval = 0.3
    static let throwTime: TimeInterval = 0.6
    static let releaseAt: TimeInterval = 0.3
    /// 곁에 붙었을 때 던질 확률
    static let throwChance = 0.25
    /// 한 번 치고 쉬는 시간 범위
    static let restRange: ClosedRange<Double> = 0.5...1.2
    /// 이보다 오래 다가가도 닿지 못하면 그 자리에서 던짐
    static let approachLimit: TimeInterval = 10
    /// 바닥이 아닌 곳(창 위)에서 이 가로 거리 안이면 내려가지 않고 던짐 (기준 크기)
    static let ledgeThrowReach: CGFloat = 500
    /// 이보다 멀면 뜀 (기준 크기)
    static let runDistance: CGFloat = 200

    init(raid: RaidCoordinator) {
        self.raid = raid
    }

    var animation: AnimationKind {
        switch move {
        case .approaching: return .walk
        case .swinging: return usesAction ? .act : .walk
        case .throwing: return usesAction ? .act : .idle
        case .resting: return .idle
        }
    }

    var animationSpeed: Double {
        if case .approaching = move { return Double(speed / PetPhysics.walkSpeed) }
        return 1
    }

    var heading: Facing? {
        if case .approaching = move { return direction }
        return nil
    }

    func begin(_ pet: Pet) {
        pet.velocity = .zero
        usesAction = pet.appearance.supports(.act)
        // 이름 글자로 정해 매번 같은 펫은 같은 거리에
        spread = CGFloat(pet.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 5) * 9
    }

    func step(_ pet: Pet, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        guard pet.followSupport(in: world) else { return AirborneBehavior.falling(then: self) }
        guard let raid, let boss = raid.liveBoss else { return context.planner.rest() }
        let target = CGPoint(x: boss.bodyRect.midX, y: boss.bodyRect.midY)
        switch move {
        case .resting(let left):
            move = left - dt > 0 ? .resting(left: left - dt) : .approaching
        case .swinging(let elapsed, let landed):
            let now = elapsed + dt
            var hit = landed
            if !landed && now >= Self.hitAt {
                hit = true
                let damage = context.planner.uniform(RaidCoordinator.meleeDamage.lowerBound, RaidCoordinator.meleeDamage.upperBound)
                raid.strike(from: pet, damage: damage)
            }
            move = now >= Self.swingTime ? rest(context) : .swinging(elapsed: now, landed: hit)
        case .throwing(let elapsed, let thrown):
            let now = elapsed + dt
            var released = thrown
            if !thrown && now >= Self.releaseAt {
                released = true
                pet.facing = target.x >= pet.position.x ? .east : .west
                pet.hurl(pet.appearance.skillStyle.projectile, at: target)
            }
            move = now >= Self.throwTime ? rest(context) : .throwing(elapsed: now, thrown: released)
        case .approaching:
            return approach(pet, boss: boss, in: world, context: context, dt: dt)
        }
        return nil
    }

    private func rest(_ context: PetContext) -> Move {
        .resting(left: context.planner.uniform(Self.restRange.lowerBound, Self.restRange.upperBound))
    }

    private func attack(_ pet: Pet, facing x: CGFloat, throwing: Bool) {
        pet.facing = x >= pet.position.x ? .east : .west
        approachTime = 0
        move = throwing ? .throwing(elapsed: 0, thrown: false) : .swinging(elapsed: 0, landed: false)
        pet.restartAnimation()
    }

    private func approach(_ pet: Pet, boss: RaidBoss, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        approachTime += dt
        let k = pet.motionScale
        let onBossFloor = abs(pet.position.y - boss.position.y) <= 3
        if approachTime > Self.approachLimit
            || (!onBossFloor && abs(boss.position.x - pet.position.x) <= Self.ledgeThrowReach * k) {
            attack(pet, facing: boss.position.x, throwing: true)
            return nil
        }
        let side: CGFloat = pet.position.x < boss.position.x ? -1 : 1
        let standX = boss.position.x + side * (boss.bodyHalfWidth * 0.7 + pet.bodyHalfWidth + spread * k)
        let gap = standX - pet.position.x
        if onBossFloor && abs(gap) <= max(4 * k, 3) {
            attack(pet, facing: boss.position.x, throwing: context.planner.chance(Self.throwChance))
            return nil
        }
        pet.facing = gap > 0 ? .east : .west
        direction = pet.facing
        speed = abs(gap) > Self.runDistance * k ? PetPhysics.sprintSpeed : PetPhysics.walkSpeed * 1.2
        let sign = pet.facing.sign
        let step = speed * k * CGFloat(dt)
        let nextX = pet.position.x + sign * (onBossFloor ? min(step, abs(gap)) : step)
        let frontNow = pet.position.x + sign * pet.bodyHalfWidth
        let frontNext = nextX + sign * pet.bodyHalfWidth
        guard world.contains(CGPoint(x: frontNext, y: pet.position.y + 1)),
              world.wall(hitMovingEast: sign > 0, from: frontNow, to: frontNext,
                         bottom: pet.position.y, top: pet.position.y + pet.bodyHeight) == nil else {
            attack(pet, facing: boss.position.x, throwing: true)
            return nil
        }
        pet.position.x = nextX
        if !pet.settle(in: world) {
            // 발판 끝에서 내려가 착지한 뒤 다시 다가감
            return AirborneBehavior.falling(drift: sign * speed * k * 0.5, then: self)
        }
        return nil
    }

    func poked(_ pet: Pet, streak: Int) -> PetBehavior? {
        GroundReaction.poked(pet, streak: streak)
    }

    func announcing(_ pet: Pet, for duration: TimeInterval) -> PetBehavior? {
        GroundReaction.announcing(pet, for: duration)
    }
}
