import Foundation

/// This object is responsible for a pet working a little while at the village workshop: at the forge it swings its
/// attack frames like a hammer (standing still when it has none), at the library it stays quietly in its idle pose.
/// The village draws the sparks or the book; this behavior only keeps the pet in place for the time.
final class WorkshopBehavior: PetBehavior {
    let name = "workingAtWorkshop"
    let occupiesSpace = true
    let branch: VillageBranch
    private let hasActionFrames: Bool
    private let duration: TimeInterval
    private var elapsed: TimeInterval = 0

    /// 한 번 일하는 시간
    static let workTime: TimeInterval = 10

    init(branch: VillageBranch, hasActionFrames: Bool, duration: TimeInterval = WorkshopBehavior.workTime) {
        self.branch = branch
        self.hasActionFrames = hasActionFrames
        self.duration = duration
    }

    var animation: AnimationKind { branch == .forge && hasActionFrames ? .act : .idle }

    func begin(_ pet: Pet) {
        pet.velocity = .zero
    }

    func step(_ pet: Pet, in world: World, context: PetContext, dt: TimeInterval) -> PetBehavior? {
        guard pet.followSupport(in: world) else { return AirborneBehavior.falling() }
        elapsed += dt
        return elapsed >= duration ? context.planner.rest() : nil
    }

    func poked(_ pet: Pet, streak: Int) -> PetBehavior? {
        GroundReaction.poked(pet, streak: streak)
    }

    func announcing(_ pet: Pet, for duration: TimeInterval) -> PetBehavior? {
        GroundReaction.announcing(pet, for: duration)
    }
}
