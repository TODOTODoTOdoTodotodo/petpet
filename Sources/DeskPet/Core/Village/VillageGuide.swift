import Foundation

/// This object is responsible for the village on the desktop: collecting what every source earns into the ledger,
/// building what the totals allow (nearby pets cheer), having a pet carry each gain on its head to the village
/// (the pet that did the work once it is free and done talking, otherwise the nearest free pet on the main display's floor),
/// answering a click on the village with up to three pets telling the next building, what is short and how to earn it,
/// and saying what to draw: the buildings in a corner of the main display and the resources pets are carrying.
/// It never reads what the work was, only that it happened.
final class VillageGuide {
    /// 장부 (앱이 저장된 것으로 바꿈)
    private(set) var ledger = VillageLedger()
    let sources: [VillageSource] = [TogetherSource(), FinishedWorkSource(), RaidSource(), SpareFindSource(), RestSource()]
    /// 숨기면 그리지 않고 나르기와 안내도 하지 않음 (자원은 쌓임)
    var isHidden = false
    /// 주 모니터 오른쪽 구석에 둠
    var onRight = false
    var language: () -> MenuLanguage = { .korean }
    var now: () -> Date = Date.init
    /// 장부가 바뀜 (저장)
    var onChange: (() -> Void)?
    /// 메뉴를 다시 그려야 함 (건물이 지어짐)
    var onBuilt: (() -> Void)?
    var onEvent: ((String) -> Void)?

    /// 나르는 펫의 행동 이름
    static let carryName = "carryingToVillage"
    static let visitName = "visitingVillage"
    /// 일을 한 펫이 한가해지기를 기다리는 시간 (Dock 아이콘을 찾아가 두드리는 길보다 길게)
    static let carrierWait: TimeInterval = VisitBehavior.timeout + 5
    /// 안내 말풍선이 떠 있는 시간 (한 줄씩 차례로)
    static let lineTime: TimeInterval = 3
    /// 구석에서 떨어진 거리, 건물 사이
    static let margin: CGFloat = 24
    static let gap: CGFloat = 6
    /// 나르는 자원 도트 한 칸 크기 (건물 도트 크기는 건물마다 정함)
    static let carryPixel: CGFloat = 2
    /// 완성을 축하할 만큼 가까운 펫
    static let cheerReach: CGFloat = 400

    private var clock: TimeInterval = 0
    private var inbox: [(event: VillageEvent, workerID: String?)] = []
    private var deliveries: [Delivery] = []
    private var carries: [String: VillageResource] = [:]
    private var lines: [(petID: String, text: String, at: TimeInterval)] = []
    private var pressed = false
    /// 이번 틱의 마을 자리 (전역 좌표, 숨겼거나 화면이 없으면 nil)
    private(set) var area: CGRect?
    private var groundID: UInt32?

    private struct Delivery {
        let resource: VillageResource
        let amount: Int
        let workerID: String?
        let deadline: TimeInterval
    }

    func use(_ ledger: VillageLedger) {
        self.ledger = ledger
    }

    private var day: String { Treasury.day(of: now()) }

    // MARK: - Input

    /// 사건 접수. worker: 그 일과 이어진 펫 (✅를 띄운 펫, 몬스터를 쓰러뜨린 펫)
    func record(_ event: VillageEvent, by worker: Pet? = nil) {
        inbox.append((event, worker?.id))
    }

    /// 마을을 누름. 마을 위였으면 true
    func press(at point: CGPoint) -> Bool {
        guard contains(point) else { return false }
        pressed = true
        return true
    }

    func contains(_ point: CGPoint) -> Bool {
        area?.insetBy(dx: -4, dy: -4).contains(point) ?? false
    }

    // MARK: - Tick

    func step(dt: TimeInterval, pets: [Pet], world: World, idleSeconds: TimeInterval, quiet: Bool) {
        clock += dt
        locate(in: world)
        let now = now()
        var gains: [(resource: VillageResource, amount: Int, workerID: String?)] = []
        for source in sources {
            let amount = source.step(dt: dt, idleSeconds: idleSeconds, quiet: quiet, ledger: ledger, now: now)
            if amount > 0 { gains.append((source.resource, amount, nil)) }
        }
        let events = inbox
        inbox.removeAll()
        for (event, workerID) in events {
            for source in sources {
                let amount = source.hear(event, ledger: ledger, now: now)
                if amount > 0 { gains.append((source.resource, amount, workerID)) }
            }
        }
        var changed = !events.isEmpty
        for gain in gains {
            let added = ledger.add(gain.resource, gain.amount, on: day)
            guard added > 0 else { continue }
            changed = true
            onEvent?("🏘️ +\(added) \(gain.resource.rawValue)")
            if !quiet && !isHidden {
                deliveries.append(Delivery(resource: gain.resource, amount: added, workerID: gain.workerID,
                                           deadline: clock + (gain.workerID == nil ? 0 : Self.carrierWait)))
            }
        }
        let finished = ledger.buildReady()
        if !finished.isEmpty {
            changed = true
            finished.forEach { celebrate($0, pets: pets, quiet: quiet) }
            onBuilt?()
        }
        if changed { onChange?() }
        deliver(pets: pets)
        if pressed {
            pressed = false
            guide(pets: pets)
        }
        speak(pets: pets)
        carries = carries.filter { id, _ in pets.contains { $0.id == id && $0.behavior.name == Self.carryName } }
    }

    // MARK: - Place

    /// 주 모니터 바닥 구석에 지은 건물 폭만큼
    private func locate(in world: World) {
        guard !isHidden, let main = world.screens.first(where: { $0.frame.origin == .zero }) ?? world.screens.first else {
            area = nil
            return
        }
        let width = layout().last.map { $0.offset + $0.size.width } ?? 0
        let height = ledger.buildings.map(\.size.height).max() ?? 0
        let x = onRight ? main.frame.maxX - Self.margin - width : main.frame.minX + Self.margin
        area = CGRect(x: x, y: main.visibleFrame.minY, width: width, height: height)
        groundID = main.id
    }

    /// 지은 건물마다 마을 왼쪽에서 떨어진 거리와 크기
    private func layout() -> [(building: VillageBuilding, offset: CGFloat, size: CGSize)] {
        var offset: CGFloat = 0
        return ledger.buildings.map { building in
            let size = building.size
            defer { offset += size.width + Self.gap }
            return (building, offset, size)
        }
    }

    private func onFloor(_ pet: Pet) -> Bool {
        guard let groundID, let owner = pet.support?.owner else { return false }
        return owner == .ground(screenID: groundID)
    }

    private func isFree(_ pet: Pet) -> Bool {
        pet.role == .resident && pet.support != nil && !pet.isDragged && !pet.isShowingNotice
            && (pet.behavior.isAtLeisure || pet.behavior is IdleBehavior)
    }

    // MARK: - Carrying

    /// 일을 한 펫이 바닥에서 한가해지면 그 펫이, 기다려도 안 되면 마을에 가까운 한가한 펫이 나름
    private func deliver(pets: [Pet]) {
        guard let area else {
            deliveries.removeAll()
            return
        }
        deliveries = deliveries.filter { delivery in
            let worker = delivery.workerID.flatMap { id in pets.first { $0.id == id } }
            // 일한 펫은 하던 일(✅ 들고 Dock 두드리기)과 말풍선을 마친 뒤에만
            if let worker, isFree(worker), worker.speech == nil, onFloor(worker), carries[worker.id] == nil {
                carry(delivery, by: worker, to: area)
                return false
            }
            guard clock >= delivery.deadline else { return true }
            let helper = pets.filter { isFree($0) && onFloor($0) && carries[$0.id] == nil }
                .min { abs($0.position.x - area.midX) < abs($1.position.x - area.midX) }
            if let helper {
                carry(delivery, by: helper, to: area)
            } else if let worker, worker.speech == nil {
                worker.say(VillageText.gained(delivery.resource, delivery.amount), for: Self.lineTime)
            }
            return false
        }
    }

    private func carry(_ delivery: Delivery, by pet: Pet, to area: CGRect) {
        pet.say(VillageText.gained(delivery.resource, delivery.amount), for: Self.lineTime)
        walk(pet, toward: area.midX, name: Self.carryName)
        carries[pet.id] = delivery.resource
        onEvent?("🏘️ [\(pet.id)] carries \(delivery.resource.rawValue)")
    }

    private func walk(_ pet: Pet, toward x: CGFloat, name: String) {
        let distance = x - pet.position.x
        guard abs(distance) > 12 else { return }
        let speed = PetPhysics.walkSpeed * pet.motionScale
        pet.switchTo(WalkBehavior(name: name, direction: distance > 0 ? .east : .west,
                                  duration: TimeInterval(abs(distance) / speed) + 2, targetX: x))
    }

    // MARK: - Talking

    /// 마을을 눌렀을 때: 가까운 펫 최대 3마리가 마을 쪽으로 걸어가며 차례로 한 줄씩
    private func guide(pets: [Pet]) {
        guard let area else { return }
        onEvent?("🏘️ village pressed")
        let speakers = pets.filter { $0.role == .resident && onFloor($0) && !$0.isDragged && !$0.isShowingNotice }
            .sorted { abs($0.position.x - area.midX) < abs($1.position.x - area.midX) }
            .prefix(3)
        guard !speakers.isEmpty else { return }
        let texts = guideLines()
        lines = texts.enumerated().map { index, text in
            let pet = speakers[speakers.startIndex + index % speakers.count]
            return (pet.id, text, clock + Double(index) * Self.lineTime)
        }
        for (index, pet) in speakers.enumerated() where isFree(pet) {
            walk(pet, toward: area.midX + CGFloat(index - 1) * 30, name: Self.visitName)
        }
    }

    /// 다음 건물, 모자란 양, 말할 자원의 얻는 법 (오늘 더 얻을 것이 없으면 내일 또)
    func guideLines() -> [String] {
        let language = language()
        let next = ledger.nextBuilding
        guard let next else { return [VillageText.next(nil, in: language)] }
        let now = now()
        let mention = ledger.resourceToMention(on: day)
        let how = mention.flatMap { resource in sources.first { $0.resource == resource } }
            .map { $0.hint(in: language, ledger: ledger, now: now) } ?? VillageText.tomorrow(in: language)
        return [VillageText.next(next, in: language), VillageText.shortfall(ledger.shortfall(for: next)), how]
    }

    private func speak(pets: [Pet]) {
        let due = lines.filter { $0.at <= clock }
        lines.removeAll { $0.at <= clock }
        for line in due {
            guard let pet = pets.first(where: { $0.id == line.petID }), !pet.isShowingNotice else { continue }
            pet.say(line.text, for: Self.lineTime)
        }
    }

    private func celebrate(_ building: VillageBuilding, pets: [Pet], quiet: Bool) {
        onEvent?("🏘️ \(building.id) built")
        guard !quiet, let area else { return }
        let text = VillageText.built(building, in: language())
        for pet in pets where pet.role == .resident && onFloor(pet) && !pet.isShowingNotice
            && abs(pet.position.x - area.midX) <= Self.cheerReach {
            pet.say(text, for: Self.lineTime)
        }
    }

    // MARK: - Drawing

    /// 그릴 것: 마을 건물(모닥불은 시계에 따라 장을 바꿈)과 펫이 머리에 인 자원
    func scenery(pets: [Pet]) -> [ItemDrawing] {
        guard let area else { return [] }
        let buildings = layout().map { place in
            ItemDrawing(id: "village.\(place.building.id)", kind: place.building.art(at: clock),
                        rect: CGRect(origin: CGPoint(x: area.minX + place.offset, y: area.minY), size: place.size), behind: true)
        }
        let side = 8 * Self.carryPixel
        let loads = pets.compactMap { pet -> ItemDrawing? in
            guard let resource = carries[pet.id] else { return nil }
            return ItemDrawing(id: "village.carry.\(pet.id)", kind: resource.art,
                               rect: CGRect(x: pet.position.x - side / 2, y: pet.position.y + pet.bodyHeight + 1, width: side, height: side))
        }
        return buildings + loads
    }

    /// 지금 이 펫이 나르는 자원 (검사용)
    func load(of pet: Pet) -> VillageResource? {
        carries[pet.id]
    }
}
