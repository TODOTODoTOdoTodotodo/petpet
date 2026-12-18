import Foundation

/// This object is responsible for a short celebration dance on the spot: a few small hops, turning to face the other
/// way before each one, then a moment of standing still.
final class DanceBehavior: PetBehavior {
    let name = "dancing"
    let animation: AnimationKind = .idle
    private let hops: Int

    /// 춤 한 번의 깡충 수
    static let hopCount = 3

    init(hops: Int = DanceBehavior.hopCount) {
        self.hops = hops
    }

    func step(_ pet: Pet, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        guard pet.followSupport(in: world) else { return AirborneBehavior.falling() }
        guard hops > 0 else { return IdleBehavior(duration: 0.6) }
        pet.facing = pet.facing.opposite
        return AirborneBehavior(name: name, launch: CGVector(dx: 0, dy: PetPhysics.hopSpeed * pet.motionScale),
                                afterLanding: DanceBehavior(hops: hops - 1))
    }

    func poked(_ pet: Pet, streak: Int) -> PetBehavior? {
        GroundReaction.poked(pet, streak: streak)
    }

    func announcing(_ pet: Pet, for duration: TimeInterval) -> PetBehavior? {
        GroundReaction.announcing(pet, for: duration)
    }
}
