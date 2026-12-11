import Foundation

/// This object is responsible for one raid monster's body on the floor of its display: walking in from an edge,
/// roaming slowly back and forth with an occasional stomp, flinching with the hit stop when struck, falling and fading
/// once its health runs out, or walking off (or fading at once during a call) when the raid ends without a win.
/// It never climbs or stands on windows, and it takes no mouse unless the user turned on helping with clicks.
final class RaidBoss {
    enum Phase: Equatable {
        /// 화면 끝에서 걸어 들어옴
        case entering
        /// 천천히 오가며 가끔 쿵
        case roaming
        /// 쓰러져 사라지는 중
        case defeated
        /// 이기지 못하고 떠나는 중 (걸어 나가거나 바로 흐려짐)
        case leaving(quickly: Bool)
        /// 다 사라짐
        case gone
    }

    /// 쿵 한 번 (가로 위치, 펫이 날아가는 거리)
    struct Stomp: Equatable {
        let x: CGFloat
        let reach: CGFloat
    }

    let appearance: PetAppearance
    let scale: CGFloat
    let screenID: UInt32
    /// 걷는 속도 배수 (몬스터 종류마다 다름)
    let speed: CGFloat
    /// 발 가운데 (전역 좌표)
    private(set) var position: CGPoint
    private(set) var facing: Facing = .west
    private(set) var phase: Phase = .entering
    private(set) var health: HealthGauge
    private(set) var animationElapsed: TimeInterval = 0
    /// 걸음 배수 (꽃 화관 옵션, 레이드 조율자가 틱마다 둠)
    var pace: CGFloat = 1
    /// 사용자가 눌러 거들 수 있는지 (레이드 조율자가 설정에 맞춰 둠. 무대가 마우스를 받을 영역을 정할 때 씀)
    var takesClicks = false
    private var hitStop = HitStop()
    /// 맞은 동작을 보여 줄 남은 시간
    private var hurtLeft: TimeInterval = 0
    /// 지금 하는 일 (걷기 목표 x, 또는 nil이면 서 있음)과 남은 시간
    private var walkTarget: CGFloat?
    private var actionLeft: TimeInterval = 0
    /// 다음 쿵까지, 쿵 진행 (0~stompTime)
    private var untilStomp: TimeInterval
    private var stompElapsed: TimeInterval?
    /// 사라지기 진행 (0~1)
    private var fade: Double = 0
    /// 들어오며 멈출 곳
    private let entryX: CGFloat

    /// 걷는 속도 (pt/s, 크기와 무관하게 느림), 들어올 때 배율
    static let walkSpeed: CGFloat = 45
    static let entrySpeed: CGFloat = 1.5
    /// 들어와 멈추는 곳 (화면 끝에서 폭 비율)
    static let entryShare: CGFloat = 0.25
    /// 쿵 간격 범위와 한 번 걸리는 시간, 그 높이 (몸 높이 비율)
    static let stompGap: ClosedRange<Double> = 6...9
    static let stompTime: TimeInterval = 0.7
    static let stompLift: CGFloat = 0.12
    /// 쓰러져 사라지는 시간, 빨리 사라지는 시간
    static let fallTime: TimeInterval = 1.4
    static let quickFadeTime: TimeInterval = 0.5
    /// 맞은 동작 시간
    static let hurtTime: TimeInterval = 0.36

    /// side: 들어오는 화면 끝. speed: 걷는 속도 배수. random: 오가기·쿵 간격 (0~1 값을 주는 함수)
    init(appearance: PetAppearance, scale: CGFloat, screen: ScreenArea, from side: Facing, health: Double,
         speed: CGFloat = 1, random: @escaping () -> Double) {
        self.appearance = appearance
        self.scale = scale
        self.speed = speed
        screenID = screen.id
        self.health = HealthGauge(maximum: health)
        self.random = random
        let half = appearance.body.width * scale / 2
        let bounds = screen.visibleFrame
        let startX = side == .west ? bounds.minX - half : bounds.maxX + half
        entryX = side == .west ? bounds.minX + bounds.width * Self.entryShare : bounds.maxX - bounds.width * Self.entryShare
        position = CGPoint(x: startX, y: Self.floorY(on: screen))
        exitX = startX
        facing = side == .west ? .east : .west
        untilStomp = Self.stompGap.lowerBound
        walkTarget = entryX
    }

    private let random: () -> Double

    // MARK: - Body

    var bodyHalfWidth: CGFloat { appearance.body.width * scale / 2 }
    var bodyHeight: CGFloat { appearance.body.height * scale }
    var motionScale: CGFloat { scale / 1.5 }
    /// 몸 사각형 (쿵 할 때 떠오름 포함)
    var bodyRect: CGRect {
        CGRect(x: position.x - bodyHalfWidth, y: position.y + lift, width: bodyHalfWidth * 2, height: bodyHeight)
    }
    /// 맞을 수 있는지 (들어오는 중·오가는 중)
    var isAlive: Bool {
        switch phase {
        case .entering, .roaming: return true
        default: return false
        }
    }
    var isGone: Bool { phase == .gone }

    var animation: AnimationKind {
        if hurtLeft > 0 || phase == .defeated { return .act }
        return walkTarget != nil && stompElapsed == nil ? .walk : .idle
    }

    /// 쿵 하며 떠오른 높이
    var lift: CGFloat {
        guard let stompElapsed else { return 0 }
        let t = CGFloat(stompElapsed / Self.stompTime)
        return sin(t * .pi) * bodyHeight * Self.stompLift
    }

    /// 맞은 떨림
    var shakeOffset: CGFloat { hitStop.offset(motionScale: motionScale) }

    /// 불투명도 (사라지는 중 줄어듦)
    var opacity: CGFloat { CGFloat(1 - fade) }

    // MARK: - Messages

    /// 맞음: 체력이 줄고 멈춰 떪. 맞을 수 없으면 false
    @discardableResult
    func hit(_ damage: Double) -> Bool {
        guard isAlive else { return false }
        health.damage(damage)
        hitStop.struck()
        hurtLeft = Self.hurtTime
        if health.isEmpty {
            phase = .defeated
            walkTarget = nil
            stompElapsed = nil
            animationElapsed = 0
        }
        return true
    }

    /// 이기지 못하고 끝남. quickly면 그 자리에서 흐려지고, 아니면 가까운 끝으로 걸어 나감
    func leave(quickly: Bool) {
        guard isAlive else { return }
        phase = .leaving(quickly: quickly)
        stompElapsed = nil
        walkTarget = quickly ? nil : exitX
    }

    private var exitX: CGFloat = 0

    // MARK: - Simulation

    /// 진행. 이번 틱에 쿵 했으면 그 쿵을 돌려줌
    func step(dt: TimeInterval, in world: World) -> Stomp? {
        health.step(dt)
        if hitStop.advance(dt) { return nil }
        animationElapsed += dt
        hurtLeft = max(hurtLeft - dt, 0)
        guard let screen = world.screens.first(where: { $0.id == screenID }) ?? world.screens.first else { return nil }
        exitX = position.x < screen.visibleFrame.midX ? screen.visibleFrame.minX - bodyHalfWidth * 1.2
            : screen.visibleFrame.maxX + bodyHalfWidth * 1.2
        switch phase {
        case .entering:
            if walk(dt, speedFactor: Self.entrySpeed) { phase = .roaming; pickAction(on: screen) }
        case .roaming:
            return roam(dt, on: screen)
        case .defeated:
            fade = min(fade + dt / Self.fallTime, 1)
            if fade >= 1 { phase = .gone }
        case .leaving(let quickly):
            if quickly || walk(dt, speedFactor: 1.6) {
                fade = min(fade + dt / Self.quickFadeTime, 1)
                if fade >= 1 { phase = .gone }
            }
        case .gone:
            break
        }
        position.y = Self.floorY(on: screen)
        return nil
    }

    private func roam(_ dt: TimeInterval, on screen: ScreenArea) -> Stomp? {
        if let elapsed = stompElapsed {
            let next = elapsed + dt
            if next >= Self.stompTime {
                stompElapsed = nil
                untilStomp = Self.stompGap.lowerBound + random() * (Self.stompGap.upperBound - Self.stompGap.lowerBound)
                pickAction(on: screen)
                return Stomp(x: position.x, reach: bodyHalfWidth + 70 * motionScale)
            }
            stompElapsed = next
            return nil
        }
        untilStomp -= dt
        if untilStomp <= 0 {
            stompElapsed = 0
            walkTarget = nil
            return nil
        }
        actionLeft -= dt
        if walkTarget != nil {
            if walk(dt) { pickAction(on: screen) }
        } else if actionLeft <= 0 {
            pickAction(on: screen)
        }
        return nil
    }

    /// 서 있기와 화면 안 다른 곳으로 걷기를 번갈아 고름
    private func pickAction(on screen: ScreenArea) {
        let bounds = screen.visibleFrame.insetBy(dx: bodyHalfWidth + 20, dy: 0)
        if walkTarget == nil && bounds.width > 0 && random() < 0.6 {
            walkTarget = bounds.minX + CGFloat(random()) * bounds.width
        } else {
            walkTarget = nil
            actionLeft = 1.5 + random() * 1.5
        }
    }

    /// 목표 쪽으로 걸음. 닿았으면 true
    private func walk(_ dt: TimeInterval, speedFactor: CGFloat = 1) -> Bool {
        guard let target = walkTarget else { return true }
        let gap = target - position.x
        if abs(gap) > 1 { facing = gap > 0 ? .east : .west }
        let step = Self.walkSpeed * speed * speedFactor * pace * CGFloat(dt)
        if abs(gap) <= step {
            position.x = target
            walkTarget = nil
            return true
        }
        position.x += gap > 0 ? step : -step
        return false
    }

    /// 그 모니터의 바닥 높이 (창은 무시, 메뉴바·Dock·작업 표시줄을 뺀 영역의 아랫변)
    static func floorY(on screen: ScreenArea) -> CGFloat {
        screen.visibleFrame.minY
    }
}
