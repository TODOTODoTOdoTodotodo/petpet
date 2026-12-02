import Foundation

/// This object is responsible for how each raid monster differs from the default one: its health, walking speed and
/// size as multipliers, looked up by the monster's skin name (Assets/Bosses). Unknown monsters behave like the default.
struct BossTraits: Equatable {
    /// 체력 배수 (펫 수로 정한 기본 체력에 곱함)
    let health: Double
    /// 걷는 속도 배수
    let speed: CGFloat
    /// 크기 배수 (화면 높이 40% 상한은 그대로)
    let size: CGFloat

    static let standard = BossTraits(health: 1, speed: 1, size: 1)

    /// 스킨 이름별 성질: 외눈 악마는 기준, 개구리는 작고 빠르게 뛰며 약함, 정령은 조금 빠름, 불꽃은 크고 느리며 단단함
    static let table: [String: BossTraits] = [
        "DemonCyclop": .standard,
        "GiantFrog": BossTraits(health: 0.8, speed: 1.5, size: 0.85),
        "GiantSpirit": BossTraits(health: 0.9, speed: 1.2, size: 0.95),
        "GiantFlam": BossTraits(health: 1.2, speed: 0.8, size: 1.1)
    ]

    static func of(_ name: String) -> BossTraits {
        table[name] ?? .standard
    }
}
