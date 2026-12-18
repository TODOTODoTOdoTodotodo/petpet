import Foundation

/// 마을 자원이 생기는 사건 (내용은 없고 종류와 횟수만)
enum VillageEvent: Equatable {
    /// AI 작업 하나가 끝남 (session: 같은 세션을 가리는 주제)
    case workFinished(session: String)
    case raidWon
    /// 남는 물건을 맡김
    case deposited(Int)
    /// 작업 리듬이 기지개를 권함
    case stretchSuggested
}

/// This object is responsible for one way the village earns one resource: counting its own signal over time
/// (`step`) or from events (`hear`), and saying how that resource is earned. The guide asks every source alike,
/// so a new way to earn is a new source rather than another branch.
protocol VillageSource: AnyObject {
    var resource: VillageResource { get }
    /// 벽돌 출처면 그 갈래 (일터를 고름)
    var branch: VillageBranch? { get }
    /// 이번 틱에 생긴 양. active: 사용 중(입력 뒤 5분 안, 통화 중 아님)
    func step(dt: TimeInterval, idleSeconds: TimeInterval, quiet: Bool, ledger: VillageLedger, now: Date) -> Int
    /// 사건 하나로 생긴 양
    func hear(_ event: VillageEvent, ledger: VillageLedger, now: Date) -> Int
    /// 얻는 법 문구 (`🧱 = 끝낸 일`)
    func hint(in language: MenuLanguage, ledger: VillageLedger, now: Date) -> String
}

extension VillageSource {
    var branch: VillageBranch? { nil }
    func step(dt: TimeInterval, idleSeconds: TimeInterval, quiet: Bool, ledger: VillageLedger, now: Date) -> Int { 0 }
    func hear(_ event: VillageEvent, ledger: VillageLedger, now: Date) -> Int { 0 }

    /// 사용 중인지 (물건이 떨어지는 시간과 같은 기준)
    static func isActive(idleSeconds: TimeInterval, quiet: Bool) -> Bool {
        idleSeconds < FindingCoordinator.idleLimit && !quiet
    }
}

/// This object is responsible for wood: one for every 30 minutes the user spends at the computer with the pets.
final class TogetherSource: VillageSource {
    static let interval: TimeInterval = 1800
    let resource = VillageResource.wood
    private var active: TimeInterval = 0

    func step(dt: TimeInterval, idleSeconds: TimeInterval, quiet: Bool, ledger: VillageLedger, now: Date) -> Int {
        guard Self.isActive(idleSeconds: idleSeconds, quiet: quiet) else { return 0 }
        active += dt
        guard active >= Self.interval else { return 0 }
        active -= Self.interval
        return 1
    }

    func hint(in language: MenuLanguage, ledger: VillageLedger, now: Date) -> String {
        VillageText.howTo(.wood, "함께한 시간", "time together", in: language)
    }
}

/// This object is responsible for bricks from finished work: one per finished AI task, counting a session at most
/// once every 10 minutes (tools report the end of every reply). These bricks lean the workshop toward the library.
final class FinishedWorkSource: VillageSource {
    static let sessionGap: TimeInterval = 600
    let resource = VillageResource.brick
    let branch: VillageBranch? = .library
    private var counted: [String: Date] = [:]

    func hear(_ event: VillageEvent, ledger: VillageLedger, now: Date) -> Int {
        guard case .workFinished(let session) = event else { return 0 }
        ledger.workFinished(at: now)
        if let last = counted[session], now.timeIntervalSince(last) < Self.sessionGap { return 0 }
        counted = counted.filter { now.timeIntervalSince($0.value) < Self.sessionGap }
        counted[session] = now
        return 1
    }

    func hint(in language: MenuLanguage, ledger: VillageLedger, now: Date) -> String {
        ledger.usesStandInBricks(at: now)
            ? VillageText.howTo(.brick, "함께한 시간", "time together", in: language)
            : VillageText.howTo(.brick, "끝낸 일", "finished work", in: language)
    }
}

/// This object is responsible for stand-in bricks: after a week without any finished work, one per hour of use so the
/// village never stalls for people who do not use AI tools. These bricks lean the workshop toward the forge.
final class StandInBrickSource: VillageSource {
    static let interval: TimeInterval = 3600
    let resource = VillageResource.brick
    let branch: VillageBranch? = .forge
    private var active: TimeInterval = 0

    func step(dt: TimeInterval, idleSeconds: TimeInterval, quiet: Bool, ledger: VillageLedger, now: Date) -> Int {
        // 끝낸 일이 오면 모은 시간도 비움
        guard ledger.usesStandInBricks(at: now) else {
            active = 0
            return 0
        }
        guard Self.isActive(idleSeconds: idleSeconds, quiet: quiet) else { return 0 }
        active += dt
        guard active >= Self.interval else { return 0 }
        active -= Self.interval
        return 1
    }

    func hint(in language: MenuLanguage, ledger: VillageLedger, now: Date) -> String {
        VillageText.howTo(.brick, "함께한 시간", "time together", in: language)
    }
}

/// This object is responsible for stone: three for every raid won.
final class RaidSource: VillageSource {
    static let perWin = 3
    let resource = VillageResource.stone

    func hear(_ event: VillageEvent, ledger: VillageLedger, now: Date) -> Int {
        event == .raidWon ? Self.perWin : 0
    }

    func hint(in language: MenuLanguage, ledger: VillageLedger, now: Date) -> String {
        VillageText.howTo(.stone, "레이드 승리", "raid wins", in: language)
    }
}

/// This object is responsible for decor: one for every spare find handed over to the village.
final class SpareFindSource: VillageSource {
    let resource = VillageResource.decor

    func hear(_ event: VillageEvent, ledger: VillageLedger, now: Date) -> Int {
        if case .deposited(let count) = event { return count }
        return 0
    }

    func hint(in language: MenuLanguage, ledger: VillageLedger, now: Date) -> String {
        VillageText.howTo(.decor, "남는 물건 맡기기", "spare finds", in: language)
    }
}

/// This object is responsible for flowers from breaks: one when the user comes back after more than 5 minutes
/// away from the keyboard and mouse, two when that break followed a stretch reminder. Time on a call is not a break.
final class RestSource: VillageSource {
    static let breakLength: TimeInterval = 300
    let resource = VillageResource.flower
    private var away = false
    private var suggested = false

    func hear(_ event: VillageEvent, ledger: VillageLedger, now: Date) -> Int {
        if event == .stretchSuggested { suggested = true }
        return 0
    }

    func step(dt: TimeInterval, idleSeconds: TimeInterval, quiet: Bool, ledger: VillageLedger, now: Date) -> Int {
        if quiet {
            away = false
            return 0
        }
        if idleSeconds >= Self.breakLength {
            away = true
            return 0
        }
        guard away, idleSeconds < 1 else { return 0 }
        away = false
        defer { suggested = false }
        return suggested ? 2 : 1
    }

    func hint(in language: MenuLanguage, ledger: VillageLedger, now: Date) -> String {
        VillageText.howTo(.flower, "쉬는 시간", "breaks", in: language)
    }
}
