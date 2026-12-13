import Foundation

/// This object is responsible for a pet running off with the mouse pointer (a prank, opt-in) and keeping it:
/// it holds the pointer in its front hand, dashes along its ledge for about a second, then keeps strolling back and
/// forth with it, pausing to look at the user, for as long as the user leaves mouse and keyboard alone.
/// It stops at walls, the screen side, the ledge end and other pets, and never falls off its ledge.
/// Where the pointer should be is read by the roster each tick; the moment the user moves the mouse or presses a key,
/// the roster takes the pointer back and the pet is startled.
final class CursorCarryBehavior: PetBehavior {
    let name = "carryingCursor"
    let occupiesSpace = true
    private var direction: Facing
    /// 지금 구간이 끝나는 때 (달리기, 멈춤, 거닐기 모두)
    private var legLength: TimeInterval
    private var elapsed: TimeInterval = 0
    private var phase: Phase = .dash
    /// 앞이 막혀 멈췄는지 (다음 거닐기는 반대쪽)
    private var blocked = false

    private enum Phase {
        /// 처음 잡고 달아남
        case dash
        /// 쥔 채 서서 사용자를 봄
        case pause
        /// 쥔 채 거닐기
        case stroll
    }

    /// 처음 달아나는 속도 배율 (평소 걷기 대비)
    static let speedFactor: CGFloat = 2.2
    /// 거닐 때 속도 배율
    static let strollFactor: CGFloat = 1.2
    /// 멈춰 서 있는 시간
    static let pauseRange: ClosedRange<TimeInterval> = 1.2...2.5
    /// 한 번 거니는 시간
    static let strollRange: ClosedRange<TimeInterval> = 1.5...4
    /// 멈출 때 혼잣말 확률
    static let pauseChatterChance = 0.3
    static let grabText = "😆"
    static let doneText = "😝"
    static let humText = "🎵"

    init(direction: Facing, duration: TimeInterval) {
        self.direction = direction
        self.legLength = duration
    }

    var animation: AnimationKind { phase == .pause ? .idle : .walk }
    var heading: Facing? { phase == .pause ? nil : direction }
    var animationSpeed: Double { Double(phase == .dash ? Self.speedFactor : Self.strollFactor) }
    /// 처음 달아나는 중인지 (잡은 직후 1초쯤)
    var isDashing: Bool { phase == .dash }

    /// 포인터를 쥔 손 (몸 앞쪽 가슴 높이)
    static func hand(of pet: Pet) -> CGPoint {
        CGPoint(x: pet.position.x + pet.facing.sign * pet.bodyHalfWidth * 0.9, y: pet.position.y + pet.bodyHeight * 0.55)
    }

    func begin(_ pet: Pet) {
        pet.facing = direction
        pet.velocity = .zero
        pet.say(Self.grabText, for: 1.2)
    }

    func step(_ pet: Pet, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        guard pet.followSupport(in: world) else { return AirborneBehavior.falling() }
        elapsed += dt
        switch phase {
        case .pause:
            if elapsed >= legLength { setOff(pet, planner: context.planner) }
        case .dash, .stroll:
            let factor = phase == .dash ? Self.speedFactor : Self.strollFactor
            if elapsed >= legLength || !advance(pet, factor: factor, in: world, context: context, dt: dt) {
                pause(pet, planner: context.planner)
            }
        }
        return nil
    }

    func poked(_ pet: Pet, streak: Int) -> PetBehavior? {
        GroundReaction.poked(pet, streak: streak)
    }

    func announcing(_ pet: Pet, for duration: TimeInterval) -> PetBehavior? {
        GroundReaction.announcing(pet, for: duration)
    }

    /// 한 틱만큼 앞으로. 벽, 화면 옆, 발판 끝, 다른 펫에 막히면 false
    private func advance(_ pet: Pet, factor: CGFloat, in world: World, context: PetContext, dt: TimeInterval) -> Bool {
        let sign = direction.sign
        let nextX = pet.position.x + sign * PetPhysics.walkSpeed * factor * pet.motionScale * CGFloat(dt)
        let front = nextX + sign * pet.bodyHalfWidth
        guard world.contains(CGPoint(x: front, y: pet.position.y + 1)),
              // 몸 전체가 발판 위에 있는 동안만 움직임 (끝에서 떨어지지 않음)
              world.ledge(atX: nextX, nearY: pet.position.y, tolerance: 1, margin: -pet.bodyHalfWidth) != nil,
              world.wall(hitMovingEast: sign > 0, from: pet.position.x + sign * pet.bodyHalfWidth, to: front,
                         bottom: pet.position.y, top: pet.position.y + pet.bodyHeight) == nil,
              PersonalSpace.blocker(ahead: pet, toX: nextX, among: context.friends) == nil else {
            blocked = true
            return false
        }
        pet.position.x = nextX
        pet.settle(in: world)
        return true
    }

    /// 쥔 채 멈춰 사용자를 봄. 처음 멈출 때는 😝와 친밀도 활약, 그 뒤로는 가끔 혼잣말
    private func pause(_ pet: Pet, planner: BehaviorPlanner) {
        if phase == .dash {
            pet.say(Self.doneText, for: 1.2)
            pet.note(.prankDone)
        } else if planner.chance(Self.pauseChatterChance) {
            pet.say(planner.chance(0.5) ? Self.doneText : Self.humText, for: 1.2)
        }
        phase = .pause
        elapsed = 0
        legLength = planner.uniform(Self.pauseRange.lowerBound, Self.pauseRange.upperBound)
    }

    /// 다시 거닐기 시작. 막혔던 쪽이면 돌아서고, 아니면 반반
    private func setOff(_ pet: Pet, planner: BehaviorPlanner) {
        if blocked || planner.chance(0.5) { direction = direction.opposite }
        blocked = false
        pet.facing = direction
        phase = .stroll
        elapsed = 0
        legLength = planner.uniform(Self.strollRange.lowerBound, Self.strollRange.upperBound)
    }
}
