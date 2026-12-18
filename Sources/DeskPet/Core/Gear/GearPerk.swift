import Foundation

/// 평소 행동 중 장비 옵션이 비중(또는 확률)을 바꾸는 선택지
enum EverydayChoice: CaseIterable {
    /// 제자리 점프
    case jump
    /// 질주
    case sprint
    /// 지쳐 쉬기
    case rest
    /// 보고 있는 창으로 스킬 도약
    case skillLeap
    /// 머리 위 창 아랫면에 매달리기
    case cling
    /// 길을 막은 펫에게 결투 걸기
    case duel
    /// 친구 쪽으로 걸어가기 (확률)
    case followFriend
}

/// 싸우는 펫 모두에게 거는 효과 (같은 효과는 여러 펫이 써도 한 번)
struct RaidAura: Equatable {
    /// 몬스터 걸음 배수
    var bossPace: CGFloat = 1
    /// 싸우는 펫 쉬는 시간 배수
    var restPace: Double = 1
    /// 시작에 📣 하고 모두 첫 다가가기를 뜀
    var rallies = false

    static let none = RaidAura()
}

/// 마을에서 맡는 말 (모자 담당)
enum VillageRole: Equatable {
    /// 다음 건물 발표, 완성 축하 시작
    case announcer
    /// 그 자원의 얻는 법, 혼잣말, 오늘 몫 끝
    case resource(VillageResource)
}

/// This object is responsible for the messages one gear option answers: how it tilts everyday choices and raid
/// attacks, how it tunes a raiding pet's speed, rest, recoil, stomp height and throws, what it adds to the
/// whole party, and which village line the pet takes on. Every answer defaults to "no change", so an option only
/// states what it actually changes.
protocol GearPerk {
    /// 기록용 영어 이름 (소문자)
    var id: String { get }
    /// 메뉴에 보일 옵션 이름과 한 줄 효과
    func title(in language: MenuLanguage) -> String
    func summary(in language: MenuLanguage) -> String

    /// 평소 선택지 비중 배수
    func everyday(_ choice: EverydayChoice) -> Double
    /// 레이드 공격 비중 배수 (곁에 붙어 고를 때만)
    func raidWeight(_ attack: RaidAttack) -> Double
    /// 레이드에서 다가가는 속도 배수
    var approachPace: CGFloat { get }
    /// 레이드에서 한 번 치고 쉬는 시간 배수
    var restPace: Double { get }
    /// 박치기 뒤 뒤로 튀는 거리 배수
    var recoilPace: CGFloat { get }
    /// 밟기 때 머리 위로 더 오르는 높이 (기준 크기)
    var stompLift: CGFloat { get }
    /// 던진 무기 피해 더하기
    var throwBonus: Double { get }
    /// 던질 무기 (기본은 캐릭터 스킬의 무기)
    func projectile(instead standard: ProjectileKind) -> ProjectileKind
    /// 쉬는 동안 곁의 펫을 응원하는 간격 (nil이면 응원하지 않음)
    var cheerInterval: TimeInterval? { get }
    /// 기차놀이에서 기관차를 맡으려 하는지
    var leadsTrain: Bool { get }
    /// 싸우는 펫 모두에게 거는 효과를 더함
    func shape(_ aura: inout RaidAura)
    /// 마을에서 맡는 말 (nil이면 맡지 않음)
    var villageRole: VillageRole? { get }
}

extension GearPerk {
    func everyday(_ choice: EverydayChoice) -> Double { 1 }
    func raidWeight(_ attack: RaidAttack) -> Double { 1 }
    var approachPace: CGFloat { 1 }
    var restPace: Double { 1 }
    var recoilPace: CGFloat { 1 }
    var stompLift: CGFloat { 0 }
    var throwBonus: Double { 0 }
    func projectile(instead standard: ProjectileKind) -> ProjectileKind { standard }
    var cheerInterval: TimeInterval? { nil }
    var leadsTrain: Bool { false }
    func shape(_ aura: inout RaidAura) {}
    var villageRole: VillageRole? { nil }
}
