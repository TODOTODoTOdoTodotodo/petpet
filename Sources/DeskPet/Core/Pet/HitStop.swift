import Foundation

/// This object is responsible for the hit feel shared by pets and raid monsters: how long a body stays stopped after
/// a hit (longer for the one hit, shorter for the one hitting) and the sideways shake of the one hit, flipping sides
/// every 0.02s and shrinking to nothing by the time the stop ends.
struct HitStop: Equatable {
    /// 멈춤 남은 시간
    private(set) var left: TimeInterval = 0
    /// 떨림 전체 시간과 지난 시간 (0이면 떨지 않음)
    private var shakeLength: TimeInterval = 0
    private var shakeAge: TimeInterval = 0

    /// 맞은 쪽·때린 쪽이 멈추는 시간
    static let struckStop: TimeInterval = 0.12
    static let strikerStop: TimeInterval = 0.05
    /// 떨림 처음 폭 (크기 1.5배 기준 pt)과 좌우가 바뀌는 간격
    static let shakeAmplitude: CGFloat = 3
    static let shakeFlip: TimeInterval = 0.02

    var isActive: Bool { left > 0 }

    /// 맞음: 멈추고 떨기 시작
    mutating func struck() {
        left = max(left, Self.struckStop)
        shakeLength = Self.struckStop
        shakeAge = 0
    }

    /// 때림: 아주 잠깐 멈춤 (떨지 않음)
    mutating func landedHit() {
        left = max(left, Self.strikerStop)
    }

    /// 시간을 보냄. 이번 틱을 멈춤으로 보냈으면 true
    mutating func advance(_ dt: TimeInterval) -> Bool {
        guard left > 0 else {
            shakeLength = 0
            return false
        }
        left = max(left - dt, 0)
        shakeAge += dt
        return true
    }

    /// 이번 순간 옆으로 옮길 거리. motionScale: 몸 크기 배율 (1.5배 기준 1)
    func offset(motionScale: CGFloat) -> CGFloat {
        guard shakeLength > 0, shakeAge < shakeLength else { return 0 }
        let fade = CGFloat(1 - shakeAge / shakeLength)
        let side: CGFloat = Int(shakeAge / Self.shakeFlip) % 2 == 0 ? 1 : -1
        return side * Self.shakeAmplitude * motionScale * fade
    }
}
