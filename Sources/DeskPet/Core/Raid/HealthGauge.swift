import Foundation

/// This object is responsible for a monster's health as the two-layer bar shows it: the red value drops at once on
/// a hit, and the white trail behind it waits 0.5s after the latest hit before sliding down to the red value.
struct HealthGauge: Equatable {
    let maximum: Double
    /// 지금 체력 (빨간 바)
    private(set) var value: Double
    /// 따라 줄어드는 흰 띠
    private(set) var trailing: Double
    /// 흰 띠가 움직이기 전 남은 기다림
    private var holdLeft: TimeInterval = 0

    /// 맞은 뒤 흰 띠가 기다리는 시간
    static let trailDelay: TimeInterval = 0.5
    /// 흰 띠가 따라가는 속도 (초당 최대 체력 비율)
    static let trailSpeed = 0.8

    init(maximum: Double) {
        self.maximum = maximum
        value = maximum
        trailing = maximum
    }

    var isEmpty: Bool { value <= 0 }
    /// 빨간 바 비율 (0~1)
    var fraction: Double { maximum > 0 ? value / maximum : 0 }
    /// 흰 띠 비율 (0~1, 빨간 바 이상)
    var trailingFraction: Double { maximum > 0 ? trailing / maximum : 0 }

    /// 피해: 빨간 바는 바로 줄고 흰 띠는 다시 기다림
    mutating func damage(_ amount: Double) {
        guard amount > 0, value > 0 else { return }
        value = max(value - amount, 0)
        holdLeft = Self.trailDelay
    }

    mutating func step(_ dt: TimeInterval) {
        guard trailing > value else { return }
        if holdLeft > 0 {
            holdLeft = max(holdLeft - dt, 0)
            return
        }
        trailing = max(trailing - maximum * Self.trailSpeed * dt, value)
    }
}
