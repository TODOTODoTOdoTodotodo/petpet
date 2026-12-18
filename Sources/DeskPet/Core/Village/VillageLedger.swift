import Foundation

/// This object is responsible for the village's record and the sums that come from it: cumulative resources that only
/// grow, today's gains under each daily cap (starting over on a new local day), which kind of work the bricks came
/// from (so the workshop leans toward the library or the forge), the buildings already built and building whatever
/// the totals now allow, how far the next building is, which short resource pets should mention,
/// spare finds left to hand over, whether stand-in bricks apply because no finished work arrived for a week, and what
/// pets already said about it today (three lines a day, each once, and one "done today" per resource).
final class VillageLedger {
    /// 끝낸 일이 이만큼 없으면 사용 시간으로 대체 벽돌
    static let standInAfter: TimeInterval = 7 * 24 * 3600

    private var record: Record

    struct Record: Codable, Equatable {
        var totals: [String: Int] = [:]
        var day = ""
        var today: [String: Int] = [:]
        var built: [String] = []
        var deposits: [String: Int] = [:]
        var startedAt: Double = 0
        var lastWorkAt: Double?
        /// 혼잣말과 오늘 몫 끝을 센 날, 그날 한 혼잣말, 그날 끝을 말한 자원
        var talkDay = ""
        var chatters: [String] = []
        var doneSaid: [String] = []
        /// 갈래별 벽돌 누적 (일터를 고름)
        var brickKinds: [String: Int] = [:]

        init(startedAt: Double) {
            self.startedAt = startedAt
        }

        init(from decoder: Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            totals = try box.decodeIfPresent([String: Int].self, forKey: .totals) ?? [:]
            day = try box.decodeIfPresent(String.self, forKey: .day) ?? ""
            today = try box.decodeIfPresent([String: Int].self, forKey: .today) ?? [:]
            built = try box.decodeIfPresent([String].self, forKey: .built) ?? []
            deposits = try box.decodeIfPresent([String: Int].self, forKey: .deposits) ?? [:]
            startedAt = try box.decodeIfPresent(Double.self, forKey: .startedAt) ?? 0
            lastWorkAt = try box.decodeIfPresent(Double.self, forKey: .lastWorkAt)
            talkDay = try box.decodeIfPresent(String.self, forKey: .talkDay) ?? ""
            chatters = try box.decodeIfPresent([String].self, forKey: .chatters) ?? []
            doneSaid = try box.decodeIfPresent([String].self, forKey: .doneSaid) ?? []
            brickKinds = try box.decodeIfPresent([String: Int].self, forKey: .brickKinds) ?? [:]
        }
    }

    init(startedAt: Date = Date()) {
        record = Record(startedAt: startedAt.timeIntervalSince1970)
        buildReady()
    }

    private init(record: Record) {
        self.record = record
        buildReady()
    }

    /// 저장된 바이트에서 복원. 읽지 못하면 빈 마을과 broken = true
    static func restore(from data: Data?, now: Date = Date()) -> (ledger: VillageLedger, broken: Bool) {
        guard let data else { return (VillageLedger(startedAt: now), false) }
        guard let record = try? JSONDecoder().decode(Record.self, from: data) else { return (VillageLedger(startedAt: now), true) }
        return (VillageLedger(record: record), false)
    }

    func encoded() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(record)) ?? Data()
    }

    // MARK: - Resources

    func total(_ resource: VillageResource) -> Int {
        record.totals[resource.rawValue] ?? 0
    }

    func earned(_ resource: VillageResource, on day: String) -> Int {
        record.day == day ? record.today[resource.rawValue] ?? 0 : 0
    }

    func canEarnMore(_ resource: VillageResource, on day: String) -> Bool {
        earned(resource, on: day) < resource.dailyCap
    }

    /// 하루 상한 안에서 더함. 실제로 더한 양을 돌려줌. branch: 그 벽돌이 온 갈래 (더한 양만큼 셈)
    @discardableResult
    func add(_ resource: VillageResource, _ amount: Int, on day: String, branch: VillageBranch? = nil) -> Int {
        guard amount > 0 else { return 0 }
        if record.day != day {
            record.day = day
            record.today = [:]
        }
        let added = min(amount, resource.dailyCap - earned(resource, on: day))
        guard added > 0 else { return 0 }
        record.today[resource.rawValue, default: 0] += added
        record.totals[resource.rawValue, default: 0] += added
        if let branch { record.brickKinds[branch.rawValue, default: 0] += added }
        return added
    }

    func bricks(from branch: VillageBranch) -> Int {
        record.brickKinds[branch.rawValue] ?? 0
    }

    /// 벽돌이 기운 갈래: 많은 쪽, 같으면 서고. 둘 다 없으면(옛 기록) 끝낸 일이 있었으면 서고, 없으면 대장간
    var leaning: VillageBranch {
        let library = bricks(from: .library), forge = bricks(from: .forge)
        if library == 0 && forge == 0 { return record.lastWorkAt == nil ? .forge : .library }
        return forge > library ? .forge : .library
    }

    // MARK: - Buildings

    var built: [String] { record.built }

    var nextBuilding: VillageBuilding? { VillagePlan.next(after: record.built, leaning: leaning) }

    /// 지은 건물 (순서대로)
    var buildings: [VillageBuilding] {
        VillagePlan.buildings.filter { record.built.contains($0.id) }
    }

    /// 그 건물까지 모자란 자원과 양 (`VillageResource.allCases` 순서)
    func shortfall(for building: VillageBuilding) -> [(resource: VillageResource, amount: Int)] {
        VillageResource.allCases.compactMap { resource in
            let missing = (building.needs[resource] ?? 0) - total(resource)
            return missing > 0 ? (resource, missing) : nil
        }
    }

    /// 누적량이 넘은 건물을 순서대로 지음. 새로 지은 건물을 돌려줌
    @discardableResult
    func buildReady() -> [VillageBuilding] {
        var finished: [VillageBuilding] = []
        while let next = nextBuilding, shortfall(for: next).isEmpty {
            record.built.append(next.id)
            finished.append(next)
        }
        return finished
    }

    /// 펫이 말할 자원: 다음 건물에 모자란 것 가운데 오늘 더 얻을 수 있고 가장 조금 모자란 것 (같으면 꽃 먼저)
    func resourceToMention(on day: String) -> VillageResource? {
        guard let next = nextBuilding else { return nil }
        let candidates = shortfall(for: next).filter { canEarnMore($0.resource, on: day) }
        return candidates.min { lhs, rhs in
            if lhs.amount != rhs.amount { return lhs.amount < rhs.amount }
            return VillageResource.hintOrder.firstIndex(of: lhs.resource)! < VillageResource.hintOrder.firstIndex(of: rhs.resource)!
        }?.resource
    }

    // MARK: - Spare finds

    func deposited(_ itemID: String) -> Int {
        record.deposits[itemID] ?? 0
    }

    /// 맡길 수 있는 수: 주운 수 - 1 - 이미 맡긴 수 (도감 수량은 줄이지 않음)
    func spare(of itemID: String, found: Int) -> Int {
        max(found - 1 - deposited(itemID), 0)
    }

    /// 남는 물건 하나를 맡김. 남는 것이 없거나 오늘 장식 몫이 찼으면 false
    func deposit(_ itemID: String, found: Int, on day: String) -> Bool {
        guard spare(of: itemID, found: found) > 0, canEarnMore(.decor, on: day) else { return false }
        record.deposits[itemID, default: 0] += 1
        return true
    }

    // MARK: - Talk

    /// 하루 혼잣말 수
    static let chattersPerDay = 3

    /// 그날 이 혼잣말을 해도 되는지 (하루 3번, 같은 문구는 한 번)
    func mayChatter(_ text: String, on day: String) -> Bool {
        let said = record.talkDay == day ? record.chatters : []
        return said.count < Self.chattersPerDay && !said.contains(text)
    }

    func chattered(_ text: String, on day: String) {
        startTalk(on: day)
        record.chatters.append(text)
    }

    /// 오늘 몫을 막 채워 아직 말하지 않은 자원인지
    func owesDoneNote(_ resource: VillageResource, on day: String) -> Bool {
        !canEarnMore(resource, on: day) && !(record.talkDay == day && record.doneSaid.contains(resource.rawValue))
    }

    func noteDone(_ resource: VillageResource, on day: String) {
        startTalk(on: day)
        record.doneSaid.append(resource.rawValue)
    }

    private func startTalk(on day: String) {
        guard record.talkDay != day else { return }
        record.talkDay = day
        record.chatters = []
        record.doneSaid = []
    }

    // MARK: - Finished work

    func workFinished(at now: Date) {
        record.lastWorkAt = now.timeIntervalSince1970
    }

    /// 일주일 동안 끝낸 일이 없어 사용 시간으로 벽돌을 대신 얻는지
    func usesStandInBricks(at now: Date) -> Bool {
        now.timeIntervalSince1970 - (record.lastWorkAt ?? record.startedAt) >= Self.standInAfter
    }
}
