import Foundation

/// 잠자리 (마을이 정해 줌)
struct Bed: Equatable {
    /// 기록용 이름 (`hut`, `tent`, `campfire`)
    let place: String
    /// 누울 가로 위치
    let x: CGFloat
    /// 안에 들어가 보이지 않는지 (오두막, 천막)
    let isInside: Bool
}

/// This object is responsible for a pet going to bed in the village while the user is away: walking along the floor to
/// its bed, then sleeping there (out of sight when the bed is inside a building), and waking where it is the moment
/// input comes back, even halfway there.
final class BedtimeBehavior: PetBehavior {
    let bed: Bed
    private var walk: WalkBehavior?
    private let sleep = SleepBehavior()
    private(set) var isAsleep = false

    /// 이만큼 가까우면 도착
    static let arrival: CGFloat = 14

    init(bed: Bed) {
        self.bed = bed
    }

    var name: String { isAsleep ? "sleepingInVillage" : "goingToBed" }
    var animation: AnimationKind { isAsleep ? .sleep : .walk }
    var effect: VisualEffect { isAsleep ? .breathing : .none }
    var heading: Facing? { isAsleep ? nil : walk?.heading }
    /// 안에서 자는 펫은 길을 막지 않음
    var occupiesSpace: Bool { !(isAsleep && bed.isInside) }
    var opacity: CGFloat { isAsleep && bed.isInside ? 0 : 1 }
    /// 안에 들어가 자는지 (지붕 위 Zzz)
    var sleepsInside: Bool { isAsleep && bed.isInside }

    func begin(_ pet: Pet) {
        pet.velocity = .zero
        let distance = bed.x - pet.position.x
        guard abs(distance) > Self.arrival else {
            pet.position.x = bed.x
            fallAsleep(pet)
            return
        }
        let speed = PetPhysics.walkSpeed * pet.motionScale
        let walk = WalkBehavior(name: "goingToBed", direction: distance > 0 ? .east : .west,
                                duration: TimeInterval(abs(distance) / speed) + 4, targetX: bed.x)
        walk.begin(pet)
        self.walk = walk
    }

    func step(_ pet: Pet, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        if isAsleep {
            return sleep.step(pet, in: world, context: context, dt: dt)
        }
        if context.idleSeconds < SleepBehavior.wakeInputSeconds {
            return SleepBehavior.wake(pet)
        }
        guard let walk, let next = walk.step(pet, in: world, context: context, dt: dt) else { return nil }
        // 도착했으면 잠, 길이 막히거나 떨어졌으면 그 행동으로
        guard abs(pet.position.x - bed.x) <= Self.arrival, pet.support != nil else { return next }
        // 잠자리 자리에 맞춰 누움 (곁의 펫과 겹치지 않게)
        pet.position.x = bed.x
        guard pet.settle(in: world) else { return AirborneBehavior.falling() }
        fallAsleep(pet)
        return nil
    }

    private func fallAsleep(_ pet: Pet) {
        walk = nil
        isAsleep = true
        sleep.begin(pet)
    }

    func poked(_ pet: Pet, streak: Int) -> PetBehavior? {
        isAsleep ? sleep.poked(pet, streak: streak) : GroundReaction.poked(pet, streak: streak)
    }

    func announcing(_ pet: Pet, for duration: TimeInterval) -> PetBehavior? {
        GroundReaction.announcing(pet, for: duration)
    }
}

/// 잠들거나 지쳐 쉬는 펫이 갈 곳을 알려 주는 쪽 (마을). 갈 곳이 없으면 nil이고 펫은 그 자리에서 자거나 쉼
protocol RestPlaces: AnyObject {
    /// 잠자리로 가는 행동
    func bed(for pet: Pet) -> PetBehavior?
    /// 쉬러 갈 가로 위치
    func restSpot(for pet: Pet) -> CGFloat?
}
