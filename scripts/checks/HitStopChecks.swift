import Foundation

/// This object is responsible for checking the hit feel of fights: a pet that is hit stops for 0.12s and shakes sideways
/// with a shrinking swing (its hat and held item along with it), the pet that hits stops for 0.05s without shaking,
/// nothing else moves while stopped, and in a play-fight both sides still finish together.
enum HitStopChecks {
    static func run(_ check: Checker) {
        stopping(check)
        shaking(check)
        drawing(check)
        sparring(check)
    }

    private static func walker(in world: World) -> Pet {
        let pet = Sim.pet(at: CGPoint(x: 400, y: 80), behavior: WalkBehavior(direction: .east, duration: 10))
        pet.settle(in: world)
        return pet
    }

    private static func stopping(_ check: Checker) {
        check.section("타격감: 멈춤")
        let world = Sim.world()
        let planner = BehaviorPlanner(random: SeededRandomSource(seed: 1))
        let hit = walker(in: world)
        Sim.run(hit, in: world, planner: planner, seconds: 0.2)
        let before = (hit.position.x, hit.animationElapsed)
        hit.struck()
        var frozenTicks = 0
        while hit.isFrozen {
            Sim.run(hit, in: world, planner: planner, seconds: Sim.dt)
            frozenTicks += 1
        }
        check.expect(abs(Double(frozenTicks) - Pet.struckStop * 60) <= 1, "맞은 쪽은 0.12초 멈춤", "\(frozenTicks) ticks")
        check.expect(hit.position.x == before.0 && hit.animationElapsed == before.1, "멈춘 동안 걷기·애니메이션이 서 있음")
        Sim.run(hit, in: world, planner: planner, seconds: 0.1)
        check.expect(hit.position.x > before.0, "멈춤이 끝나면 하던 걸음을 이어 감")

        let striker = walker(in: world)
        striker.landedHit()
        var strikerTicks = 0
        var strikerShook = false
        while striker.isFrozen {
            if striker.shakeOffset != 0 { strikerShook = true }
            Sim.run(striker, in: world, planner: planner, seconds: Sim.dt)
            strikerTicks += 1
        }
        check.expect(abs(Double(strikerTicks) - Pet.strikerStop * 60) <= 1 && !strikerShook, "때린 쪽은 0.05초만 멈추고 떨지 않음",
                     "\(strikerTicks) ticks")
        striker.struck()
        striker.landedHit()
        var both = 0
        while striker.isFrozen {
            Sim.run(striker, in: world, planner: planner, seconds: Sim.dt)
            both += 1
        }
        check.expect(abs(Double(both) - Pet.struckStop * 60) <= 1, "겹치면 긴 멈춤을 따름", "\(both) ticks")
    }

    private static func shaking(_ check: Checker) {
        check.section("타격감: 맞은 쪽만 옆으로 떨림")
        let world = Sim.world()
        let planner = BehaviorPlanner(random: SeededRandomSource(seed: 2))
        let pet = walker(in: world)
        pet.struck()
        var offsets: [CGFloat] = []
        while pet.isFrozen {
            offsets.append(pet.shakeOffset)
            Sim.run(pet, in: world, planner: planner, seconds: Sim.dt)
        }
        let magnitudes = offsets.map(abs)
        let flips = zip(offsets, offsets.dropFirst()).filter { $0.0 * $0.1 < 0 }.count
        check.expect(abs((offsets.first ?? 0) - Pet.shakeAmplitude * pet.motionScale) < 0.001, "맞자마자 가장 크게 떪",
                     "\(offsets)")
        check.expect(flips >= 4, "좌우로 번갈아 떪", "\(flips) flips")
        check.expect(zip(magnitudes, magnitudes.dropFirst()).allSatisfy { $0.0 >= $0.1 }, "떨림이 점점 줄어듦", "\(magnitudes)")
        check.expect(pet.shakeOffset == 0, "멈춤이 끝나면 떨림도 끝")
    }

    private static func drawing(_ check: Checker) {
        check.section("타격감: 그림이 함께 떪")
        let world = Sim.world()
        let pet = walker(in: world)
        pet.hat = HatCatalog.all.first
        pet.heldItem = ItemCatalog.all.first
        let composer = SceneComposer<String> { _ in SpriteFrame(texture: "Check", mirrored: false) }
        guard let still = composer.compose([pet]).pets.first else {
            check.expect(false, "그림이 나옴")
            return
        }
        pet.struck()
        guard let shaken = composer.compose([pet]).pets.first else { return }
        let dx = shaken.rect.minX - still.rect.minX
        check.expect(dx == pet.shakeOffset && dx != 0, "몸 그림이 떨림만큼 옆으로", "\(dx)")
        check.expect(shaken.hat.map { $0.frame.rect.minX - (still.hat?.frame.rect.minX ?? 0) } == dx
                     && shaken.held.map { $0.rect.minX - (still.held?.rect.minX ?? 0) } == dx, "모자·든 물건도 함께 떪")
        check.expect(shaken.speechAnchor == still.speechAnchor && shaken.foot == still.foot, "말풍선 자리와 발 위치는 그대로")
    }

    private static func sparring(_ check: Checker) {
        check.section("타격감: 펫끼리 대결")
        let world = Sim.world()
        let planner = BehaviorPlanner(random: SeededRandomSource(seed: 3))
        let match = SparMatch(rounds: 3, firstAttacker: 0, winner: 0)
        let left = Sim.pet(at: CGPoint(x: 400, y: 80), behavior: IdleBehavior(duration: 1))
        let right = Pet(id: "Right", appearance: FakeAppearance(hasAction: true), scale: 1.5,
                        position: CGPoint(x: 440, y: 80), behavior: IdleBehavior(duration: 1))
        [left, right].forEach { $0.settle(in: world) }
        left.switchTo(SparBehavior(match: match, side: 0, opponentX: right.position.x, hasActionFrames: false))
        right.switchTo(SparBehavior(match: match, side: 1, opponentX: left.position.x, hasActionFrames: true))
        let context = PetContext(cursor: nil, planner: planner)
        // 펫마다 멈춘 구간의 길이(틱)를 차례로 모음
        var stops: [String: [Int]] = [:]
        var running: [String: Int] = [:]
        var shook = Set<String>()
        var ended: [String: Int] = [:]
        for tick in 0..<(5 * 60) {
            for pet in [left, right] {
                pet.step(dt: Sim.dt, in: world, context: context)
                if pet.isFrozen {
                    running[pet.id, default: 0] += 1
                } else if let length = running.removeValue(forKey: pet.id) {
                    stops[pet.id, default: []].append(length)
                }
                if pet.shakeOffset != 0 { shook.insert(pet.id) }
                if ended[pet.id] == nil, !(pet.behavior is SparBehavior) { ended[pet.id] = tick }
            }
        }
        // 세 라운드: 왼쪽이 먼저 때리므로 왼쪽은 짧게·길게·짧게, 오른쪽은 길게·짧게·길게
        let kinds = { (id: String) in (stops[id] ?? []).map { Double($0) >= Pet.struckStop * 60 - 1 ? "struck" : "striker" } }
        check.expect(kinds(left.id) == ["striker", "struck", "striker"] && kinds(right.id) == ["struck", "striker", "struck"],
                     "때릴 때마다 짧게, 맞을 때마다 길게 멈춤", "\(stops)")
        let short = stops.values.flatMap { $0 }.filter { Double($0) < Pet.struckStop * 60 - 1 }
        check.expect(short.allSatisfy { abs(Double($0) - Pet.strikerStop * 60) <= 1 }, "짧은 멈춤은 0.05초", "\(short)")
        check.expect(shook == [left.id, right.id], "맞은 쪽은 매번 떪")
        check.expect(ended[left.id] != nil && ended[left.id] == ended[right.id], "멈춤 길이가 달라도 둘이 같은 순간에 끝남",
                     "\(ended)")
    }
}
