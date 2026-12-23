import Foundation

/// 아이콘에 보일 그림: 동작과 그 동작의 몇 번째 프레임
struct RunnerPose: Equatable {
    let kind: AnimationKind
    let frame: Int
}

/// This object is responsible for which picture the menu bar or tray pet shows: a walk whose laps per second
/// follow the CPU load whatever the skin's frame count, a nap while the user is away, or standing still.
struct IconRunner {
    static let slowestLaps = 0.5
    static let fastestLaps = 3.0
    static let napFrame: TimeInterval = 0.6

    /// 걷기 한 바퀴 안의 자리 (0 이상 1 미만). 빠르기가 바뀌어도 이어짐
    private var lap = 0.0
    private var napping: TimeInterval = 0

    /// 부하(0~1) → 초당 걷기 바퀴 수
    static func laps(at load: Double) -> Double {
        slowestLaps + (fastestLaps - slowestLaps) * min(max(load, 0), 1)
    }

    /// 시간을 흘리고 지금 그림을 고름. frames: 그 동작의 프레임 수
    mutating func advance(_ dt: TimeInterval, load: Double, isAway: Bool, holdsStill: Bool, frames: (AnimationKind) -> Int) -> RunnerPose {
        if holdsStill { return RunnerPose(kind: .idle, frame: 0) }
        if isAway {
            napping += dt
            return RunnerPose(kind: .sleep, frame: Int(napping / Self.napFrame) % max(frames(.sleep), 1))
        }
        napping = 0
        lap = (lap + dt * Self.laps(at: load)).truncatingRemainder(dividingBy: 1)
        let count = max(frames(.walk), 1)
        return RunnerPose(kind: .walk, frame: min(Int(lap * Double(count)), count - 1))
    }
}
