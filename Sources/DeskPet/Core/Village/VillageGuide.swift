import Foundation

/// This object is responsible for the village on the desktop: collecting what every source earns into the ledger,
/// building what the totals allow (nearby pets cheer), having a pet carry each gain on its head to the village
/// (the pet that did the work once it is free and done talking, otherwise the nearest free pet on the main display's floor),
/// answering a click on the village with up to three pets telling the next building, what is short and how to earn it,
/// and saying what to draw: the buildings in a corner of the main display and the resources pets are carrying.
/// Stage 2 adds the pets' own talk (a few unprompted lines a day and "done today" once per resource, never during calls,
/// raids or fast typing), hat roles that pick who says what, a dance when something is built, and beds: pets going
/// to sleep walk to the hut, the tent or the campfire, and tired pets rest by the garden.
/// Stage 3a sends one free pet to work at the library or the forge for every half hour of use once one is built.
/// It never reads what the work was, only that it happened.
final class VillageGuide: RestPlaces {
    /// 장부 (앱이 저장된 것으로 바꿈)
    private(set) var ledger = VillageLedger()
    let sources: [VillageSource] = [TogetherSource(), FinishedWorkSource(), StandInBrickSource(), RaidSource(), SpareFindSource(),
                                    RestSource()]
    /// 숨기면 그리지 않고 나르기와 안내도 하지 않음 (자원은 쌓임)
    var isHidden = false
    /// 주 모니터 오른쪽 구석에 둠
    var onRight = false
    /// 혼잣말과 오늘 몫 끝 (메뉴 ▸ 마을 ▸ 마을 수다)
    var chatters = true
    var random: RandomSource = SystemRandomSource()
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
    /// 대장 다음 펫들이 ♪ 하기까지
    static let cheerDelay: TimeInterval = 1
    /// 춤추러 마을까지 걷는 가장 긴 시간
    static let danceWalk: TimeInterval = 6
    /// 모닥불 곁 잠자리 사이 (가장 좁을 때, 몸이 크면 몸 폭만큼)
    static let spacing: CGFloat = 30
    /// 춤추는 펫 사이 (깡충 뛰며 서로 부딪치지 않게)
    static let danceSpacing: CGFloat = 44
    /// 혼잣말: 켜고 나서 처음까지, 혼잣말 사이 최소, 확률을 보는 간격과 확률
    static let chatterStart: TimeInterval = 15 * 60
    static let chatterGap: TimeInterval = 30 * 60
    static let chatterCheck: TimeInterval = 60
    static let chatterChance = 0.1
    /// 빠른 타이핑(초당 3타 넘게) 뒤 말하지 않는 시간
    static let typingHush: TimeInterval = 10
    /// 오두막과 천막에 들어가 자는 펫 수
    static let hutBeds = 3
    static let tentBeds = 1
    /// 지친 펫이 꽃밭까지 걸어가는 거리
    static let restReach: CGFloat = 300
    /// 일터에 일하러 가는 사용 시간 간격
    static let workInterval: TimeInterval = 30 * 60
    static let workName = "toWorkshop"

    private var clock: TimeInterval = 0
    private var inbox: [(event: VillageEvent, workerID: String?)] = []
    private var deliveries: [Delivery] = []
    private var carries: [String: VillageResource] = [:]
    private var lines: [(petID: String, text: String, at: TimeInterval)] = []
    private var pressed = false
    private var lastChatter: TimeInterval?
    private var sinceChatterCheck: TimeInterval = 0
    private var lastFastTyping = -TimeInterval.infinity
    /// 일하러 갈 때까지 모은 사용 시간
    private var workDue: TimeInterval = 0
    /// 오늘 몫 끝을 말할 차례 (자원, 때)
    private var doneNotes: [(resource: VillageResource, at: TimeInterval)] = []
    /// 잠자리를 받은 펫
    private var beds: [String: Bed] = [:]
    private var mainFrame: CGRect?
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

    /// raiding: 레이드 중, typingRate: 지금 타이핑 빠르기 (초당)
    func step(dt: TimeInterval, pets: [Pet], world: World, idleSeconds: TimeInterval, quiet: Bool,
              raiding: Bool = false, typingRate: Double = 0) {
        clock += dt
        if typingRate >= TypingCoordinator.joinRate { lastFastTyping = clock }
        // 혼잣말과 오늘 몫 끝을 해도 되는 때
        let calm = !quiet && !raiding && clock - lastFastTyping >= Self.typingHush && chatters && !isHidden
        locate(in: world)
        let now = now()
        var gains: [(resource: VillageResource, amount: Int, workerID: String?, branch: VillageBranch?)] = []
        for source in sources {
            let amount = source.step(dt: dt, idleSeconds: idleSeconds, quiet: quiet, ledger: ledger, now: now)
            if amount > 0 { gains.append((source.resource, amount, nil, source.branch)) }
        }
        let events = inbox
        inbox.removeAll()
        for (event, workerID) in events {
            for source in sources {
                let amount = source.hear(event, ledger: ledger, now: now)
                if amount > 0 { gains.append((source.resource, amount, workerID, source.branch)) }
            }
        }
        var changed = !events.isEmpty
        for gain in gains {
            let added = ledger.add(gain.resource, gain.amount, on: day, branch: gain.branch)
            guard added > 0 else { continue }
            changed = true
            onEvent?("🏘️ +\(added) \(gain.resource.rawValue)")
            if !quiet && !isHidden {
                deliveries.append(Delivery(resource: gain.resource, amount: added, workerID: gain.workerID,
                                           deadline: clock + (gain.workerID == nil ? 0 : Self.carrierWait)))
            }
            // 오늘 몫을 막 채움: 나르기 말풍선 뒤에 한 번 (말하지 못하는 때면 그날은 건너뜀)
            if ledger.owesDoneNote(gain.resource, on: day) {
                ledger.noteDone(gain.resource, on: day)
                if calm { doneNotes.append((gain.resource, clock + Self.lineTime)) }
            }
        }
        let finished = ledger.buildReady()
        if !finished.isEmpty {
            changed = true
            finished.forEach { celebrate($0, pets: pets, quiet: quiet, raiding: raiding) }
            onBuilt?()
        }
        if changed { onChange?() }
        deliver(pets: pets)
        if pressed {
            pressed = false
            guide(pets: pets)
        }
        speak(pets: pets)
        sayDone(pets: pets, calm: calm)
        chatter(dt: dt, pets: pets, calm: calm)
        let busy = quiet || raiding || clock - lastFastTyping < Self.typingHush
        sendToWork(dt: dt, pets: pets, active: TogetherSource.isActive(idleSeconds: idleSeconds, quiet: quiet), busy: busy)
        carries = carries.filter { id, _ in pets.contains { $0.id == id && $0.behavior.name == Self.carryName } }
        beds = beds.filter { id, _ in pets.contains { $0.id == id && $0.behavior is BedtimeBehavior } }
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
        mainFrame = main.frame
    }

    /// 그 건물의 전역 자리 (지었고 보일 때)
    private func rect(of buildingID: String) -> CGRect? {
        guard let area, let place = layout().first(where: { $0.building.id == buildingID }) else { return nil }
        return CGRect(origin: CGPoint(x: area.minX + place.offset, y: area.minY), size: place.size)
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

    /// 마을 가운데에 가장 가까운 펫
    private func nearest(_ pets: [Pet]) -> Pet? {
        guard let area else { return pets.first }
        return pets.min { abs($0.position.x - area.midX) < abs($1.position.x - area.midX) }
    }

    /// 그 말을 맡은 펫 가운데 마을에 가장 가까운 펫 (모자 담당)
    private func speaker(for role: VillageRole?, among pets: [Pet]) -> Pet? {
        guard let role else { return nil }
        return nearest(pets.filter { $0.loadout.villageRole == role })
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
        // 첫 줄은 대장, 얻는 법은 그 자원을 맡은 펫이 가까운 셋 안에 있으면 그 펫
        let roles: [VillageRole?] = [.announcer, nil, ledger.resourceToMention(on: day).map { .resource($0) }]
        let group = Array(speakers)
        lines = texts.enumerated().map { index, text in
            let role = index < roles.count ? roles[index] : nil
            let pet = speaker(for: role, among: group) ?? group[index % group.count]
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

    /// 대장(없으면 가장 가까운 펫)이 완성을 알리고 곁의 펫은 ♪, 한가한 펫은 마을로 와 춤 (레이드 중이면 말만)
    private func celebrate(_ building: VillageBuilding, pets: [Pet], quiet: Bool, raiding: Bool) {
        onEvent?("🏘️ \(building.id) built")
        guard !quiet, let area else { return }
        let near = pets.filter { $0.role == .resident && onFloor($0) && !$0.isShowingNotice
            && abs($0.position.x - area.midX) <= Self.cheerReach }
        guard let lead = speaker(for: .announcer, among: near) ?? nearest(near) else { return }
        lead.say(VillageText.built(building, in: language()), for: Self.lineTime)
        for pet in near where pet !== lead {
            lines.append((pet.id, VillageText.cheer, clock + Self.cheerDelay))
        }
        guard !raiding else { return }
        let dancers = near.filter(isFree)
        for (index, pet) in dancers.enumerated() {
            let x = area.midX + (CGFloat(index) - CGFloat(dancers.count - 1) / 2) * Self.danceSpacing
            let distance = x - pet.position.x
            guard abs(distance) > 12 else {
                pet.switchTo(DanceBehavior())
                continue
            }
            let speed = PetPhysics.walkSpeed * pet.motionScale
            pet.switchTo(WalkBehavior(name: Self.visitName, direction: distance > 0 ? .east : .west,
                                      duration: min(TimeInterval(abs(distance) / speed) + 1, Self.danceWalk), targetX: x,
                                      then: DanceBehavior()))
        }
    }

    /// 한가하고 깨어 있는 펫 (잠든 펫은 말하지 않음)
    private func isAwake(_ pet: Pet) -> Bool {
        !(pet.behavior is SleepBehavior) && !(pet.behavior is BedtimeBehavior)
    }

    /// 오늘 몫 끝: 맡은 펫, 없으면 그 자원을 나르는 펫, 그도 없으면 가까운 한가한 펫
    private func sayDone(pets: [Pet], calm: Bool) {
        let due = doneNotes.filter { $0.at <= clock }
        doneNotes.removeAll { $0.at <= clock }
        guard calm, area != nil else { return }
        let awake = pets.filter { $0.role == .resident && onFloor($0) && !$0.isShowingNotice && !$0.isDragged && isAwake($0) }
        for note in due {
            let pet = speaker(for: .resource(note.resource), among: awake)
                ?? awake.first { carries[$0.id] == note.resource }
                ?? nearest(awake.filter(isFree))
            guard let pet else { continue }
            pet.say(VillageText.doneToday(note.resource, in: language()), for: Self.lineTime)
            onEvent?("🏘️ [\(pet.id)] done \(note.resource.rawValue)")
        }
    }

    /// 혼잣말: 켜고 15분 뒤부터, 30분 넘게 띄워 매분 10% 확률로. 하루 3번, 같은 말은 한 번
    private func chatter(dt: TimeInterval, pets: [Pet], calm: Bool) {
        sinceChatterCheck += dt
        guard sinceChatterCheck >= Self.chatterCheck else { return }
        sinceChatterCheck = 0
        guard calm, area != nil, clock >= Self.chatterStart,
              clock - (lastChatter ?? -.infinity) >= Self.chatterGap, random.chance(Self.chatterChance),
              let next = ledger.nextBuilding, let resource = ledger.resourceToMention(on: day),
              let amount = ledger.shortfall(for: next).first(where: { $0.resource == resource })?.amount else { return }
        let text = VillageText.almost(next, resource, amount, in: language())
        guard ledger.mayChatter(text, on: day) else { return }
        let free = pets.filter { isFree($0) && onFloor($0) && $0.speech == nil }
        guard let pet = speaker(for: .resource(resource), among: free) ?? nearest(free) else { return }
        pet.say(text, for: Self.lineTime)
        ledger.chattered(text, on: day)
        lastChatter = clock
        onChange?()
        onEvent?("🏘️ [\(pet.id)] chatter \(text)")
    }

    // MARK: - Workshop

    /// 지은 일터 (서고나 대장간)
    private var workshop: VillageBuilding? {
        ledger.buildings.first { $0.branch != nil }
    }

    /// 사용 중 30분이 찰 때마다 한가한 펫 하나가 일터에서 10초 일함 (바쁜 때는 조용해질 때까지 기다림)
    private func sendToWork(dt: TimeInterval, pets: [Pet], active: Bool, busy: Bool) {
        guard let workshop, let branch = workshop.branch, let place = rect(of: workshop.id) else { return }
        if active { workDue += dt }
        guard workDue >= Self.workInterval, !busy else { return }
        let free = pets.filter { isFree($0) && onFloor($0) && carries[$0.id] == nil }
        guard let pet = speaker(for: .resource(.brick), among: free)
                ?? free.min(by: { abs($0.position.x - place.midX) < abs($1.position.x - place.midX) }) else { return }
        workDue = 0
        let work = WorkshopBehavior(branch: branch, hasActionFrames: pet.appearance.supports(.act))
        let distance = place.midX - pet.position.x
        if abs(distance) <= 12 {
            pet.switchTo(work)
        } else {
            let speed = PetPhysics.walkSpeed * pet.motionScale
            pet.switchTo(WalkBehavior(name: Self.workName, direction: distance > 0 ? .east : .west,
                                      duration: TimeInterval(abs(distance) / speed) + 2, targetX: place.midX, then: work))
        }
        onEvent?("🏘️ [\(pet.id)] goes to work \(branch.rawValue)")
    }

    // MARK: - Beds

    /// 주 모니터 바닥의 펫이 잠들 때: 오두막 3, 천막 1, 나머지는 모닥불 양옆
    func bed(for pet: Pet) -> PetBehavior? {
        guard area != nil, pet.role == .resident, onFloor(pet), let mainFrame else { return nil }
        beds[pet.id] = nil
        func taken(_ place: String) -> Int { beds.values.filter { $0.place == place }.count }
        let bed: Bed
        if let hut = rect(of: "hut"), taken("hut") < Self.hutBeds {
            bed = Bed(place: "hut", x: hut.midX, isInside: true)
        } else if let tent = rect(of: "tent"), taken("tent") < Self.tentBeds {
            bed = Bed(place: "tent", x: tent.midX, isInside: true)
        } else if let fire = rect(of: "campfire") {
            // 모닥불 양옆으로 번갈아, 몸 폭만큼 띄우고 화면 밖 자리는 건너뜀
            let step = max(Self.spacing, pet.bodyHalfWidth * 2 + 4)
            var spots: [CGFloat] = []
            for index in 1...40 {
                let reach = CGFloat(index) * step
                spots += [fire.midX - reach, fire.midX + reach]
            }
            let low = mainFrame.minX + Self.margin
            let high = mainFrame.maxX - Self.margin
            let used = beds.values.filter { $0.place == "campfire" }.map(\.x)
            guard let x = spots.first(where: { spot in
                spot >= low && spot <= high && !used.contains { abs($0 - spot) < step - 1 }
            }) else { return nil }
            bed = Bed(place: "campfire", x: x, isInside: false)
        } else {
            return nil
        }
        beds[pet.id] = bed
        onEvent?("🏘️ [\(pet.id)] goes to bed \(bed.place)")
        return BedtimeBehavior(bed: bed)
    }

    /// 지친 펫이 꽃밭 300pt 안이면 꽃밭 가운데
    func restSpot(for pet: Pet) -> CGFloat? {
        guard pet.role == .resident, onFloor(pet), let garden = rect(of: "garden"),
              abs(garden.midX - pet.position.x) <= Self.restReach else { return nil }
        return garden.midX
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
        // 안에서 자는 펫이 있는 건물 지붕 위 Zzz
        let sleepers = Set(pets.compactMap { ($0.behavior as? BedtimeBehavior).flatMap { $0.sleepsInside ? $0.bed.place : nil } })
        let snores = layout().filter { sleepers.contains($0.building.id) }.map { place in
            ItemDrawing(id: "village.zzz.\(place.building.id)", kind: Self.zzz(at: clock),
                        rect: CGRect(x: area.minX + place.offset + place.size.width - side, y: area.minY + place.size.height + 2,
                                     width: side, height: side))
        }
        let loads = pets.compactMap { pet -> ItemDrawing? in
            guard let resource = carries[pet.id] else { return nil }
            return ItemDrawing(id: "village.carry.\(pet.id)", kind: resource.art,
                               rect: CGRect(x: pet.position.x - side / 2, y: pet.position.y + pet.bodyHeight + 1, width: side, height: side))
        }
        // 일터에서 일하는 펫: 대장간은 펫 앞 발치에 불티, 서고는 머리 위에 책
        let work = pets.compactMap { pet -> ItemDrawing? in
            guard let job = pet.behavior as? WorkshopBehavior else { return nil }
            let forge = job.branch == .forge
            let x = forge ? pet.position.x + pet.facing.sign * (pet.bodyHalfWidth + side / 2) : pet.position.x
            let y = forge ? pet.position.y : pet.position.y + pet.bodyHeight + 1
            return ItemDrawing(id: "village.work.\(pet.id)", kind: forge ? Self.sparks(at: clock) : Self.book,
                               rect: CGRect(x: x - side / 2, y: y, width: side, height: side))
        }
        return buildings + snores + loads + work
    }

    /// 대장간 불티 (두 장이 번갈아)
    static func sparks(at time: TimeInterval) -> ItemKind {
        let frame = Int(time / 0.2) % 2
        let rows = frame == 0
            ? ["........", ".y....o.", "...o....", "o...y...", "..y...y.", "...oo...", "..oyyo..", "........"]
            : ["...o....", "......y.", ".y..o...", "....y..o", ".o......", "...yy...", "..oyyo..", "........"]
        return ItemKind(id: "village.sparks.\(frame)", englishName: "Sparks", koreanName: "불티", rows: rows,
                        palette: ["y": 0xFFE066, "o": 0xF08A24], rarity: .common, weight: 0)
    }

    /// 서고에서 읽는 책
    static let book = ItemKind(
        id: "village.book", englishName: "Book", koreanName: "책",
        rows: ["........", ".kkkkkk.", "kwwkwwwk", "kwwkwwwk", "kwwkwwwk", "kwwkwwwk", ".kkkkkk.", "........"],
        palette: ["k": 0x5A3A22, "w": 0xFFF6DE], rarity: .common, weight: 0)

    /// 지붕 위 Zzz (두 장이 번갈아)
    static func zzz(at time: TimeInterval) -> ItemKind {
        let frame = Int(time / 0.8) % 2
        let rows = frame == 0
            ? ["........", "....zzzz", "......z.", ".....z..", "....zzzz", "zzz.....", ".z......", "zzz....."]
            : ["zzzz....", "..z.....", ".z......", "zzzz....", ".....zzz", "......z.", ".....zzz", "........"]
        return ItemKind(id: "village.zzz.\(frame)", englishName: "Zzz", koreanName: "Zzz", rows: rows,
                        palette: ["z": 0x5B6EE1], rarity: .common, weight: 0)
    }

    /// 지금 이 펫이 나르는 자원 (검사용)
    func load(of pet: Pet) -> VillageResource? {
        carries[pet.id]
    }
}
