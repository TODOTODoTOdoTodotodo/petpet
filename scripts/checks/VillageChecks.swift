import Foundation

/// This object is responsible for checking the village (stage 1): the ledger only grows and respects daily caps,
/// buildings follow cumulative needs, pets mention the right short resource, each source earns as designed,
/// a pet carries each gain to the corner of the main display, pressing the village makes pets explain it,
/// hiding and calls keep the pets out of it while resources still count, and the menu hands over spare finds.
/// Stage 2: unprompted lines and "done today" with their limits and quiet times, hat roles, the build dance,
/// beds in the hut, tent and by the campfire, and resting by the garden.
/// Stage 3a: bricks counted by kind of work, the library or forge that follows, pets going to work there,
/// and the collection showing how many of each find were given to the village.
enum VillageChecks {
    static func run(_ check: Checker) {
        ledger(check)
        sources(check)
        guide(check)
        menu(check)
        texts(check)
        talk(check)
        celebration(check)
        beds(check)
        workshop(check)
    }

    private static let start = Date(timeIntervalSince1970: 1_800_000_000)
    private static let day = 24.0 * 3600

    // MARK: - Ledger

    private static func ledger(_ check: Checker) {
        check.section("마을: 장부와 건물")
        let book = VillageLedger(startedAt: start)
        check.expect(book.built == ["campfire"] && book.nextBuilding?.id == "tent", "처음부터 모닥불, 다음은 천막")
        check.expect(book.add(.wood, 20, on: "d1") == 16 && book.add(.wood, 1, on: "d1") == 0, "하루 상한을 넘지 않음 (목재 16)")
        check.expect(book.add(.wood, 1, on: "d2") == 1 && book.total(.wood) == 17 && book.earned(.wood, on: "d2") == 1,
                     "날이 바뀌면 다시 셈, 누적은 그대로")
        check.expect(book.buildReady().map(\.id) == ["tent"] && book.total(.wood) == 17, "누적이 넘으면 지어지고 자원은 줄지 않음")
        check.expect(VillageText.shortfall(book.shortfall(for: book.nextBuilding!)) == "🧱8", "오두막까지 모자란 양", VillageText.shortfall(book.shortfall(for: book.nextBuilding!)))

        let tie = VillageLedger(startedAt: start)
        tie.add(.wood, 16, on: "d1")
        tie.add(.brick, 8, on: "d1")
        tie.add(.flower, 6, on: "d1")
        tie.add(.decor, 5, on: "d1")
        tie.buildReady()
        check.expect(tie.nextBuilding?.id == "garden", "목재와 벽돌로 천막, 오두막까지", "\(tie.built)")
        check.expect(tie.resourceToMention(on: "d1") == nil, "모자란 자원이 오늘 모두 찼으면 말할 것 없음 (내일 또)")
        check.expect(tie.resourceToMention(on: "d2") == .flower, "가장 조금 모자란 것, 꽃 4 < 목재 8",
                     "\(String(describing: tie.resourceToMention(on: "d2")))")
        tie.add(.wood, 4, on: "d2")
        check.expect(tie.resourceToMention(on: "d2") == .flower, "같은 양이면 꽃을 먼저 (쉬라는 말 먼저)")

        check.expect(book.spare(of: "acorn", found: 3) == 2 && book.deposit("acorn", found: 3, on: "d2")
                     && book.spare(of: "acorn", found: 3) == 1, "맡길 수 있는 수 = 주운 수 - 1 - 맡긴 수")
        check.expect(!book.deposit("shell", found: 1, on: "d2"), "하나뿐인 물건은 맡기지 않음")
        tie.add(.decor, 5, on: "d2")
        check.expect(!tie.deposit("acorn", found: 9, on: "d2"), "오늘 장식 몫이 찼으면 맡기지 않음")

        check.expect(!book.usesStandInBricks(at: start.addingTimeInterval(6 * day))
                     && book.usesStandInBricks(at: start.addingTimeInterval(7 * day)), "일주일 동안 끝낸 일이 없으면 대체 벽돌")
        book.workFinished(at: start.addingTimeInterval(7 * day))
        check.expect(!book.usesStandInBricks(at: start.addingTimeInterval(8 * day)), "끝낸 일이 오면 대체 벽돌 멈춤")

        let (again, broken) = VillageLedger.restore(from: book.encoded())
        check.expect(!broken && again.total(.wood) == 17 && again.built == book.built && again.deposited("acorn") == 1,
                     "저장했다 다시 열면 같음")
        let (empty, bad) = VillageLedger.restore(from: Data("not json".utf8), now: start)
        check.expect(bad && empty.built == ["campfire"] && empty.total(.wood) == 0, "깨진 기록이면 모닥불부터")
        let archive = VillageMemoryArchive(data: Data("x".utf8))
        _ = VillageStore(archive: archive).load()
        check.expect(archive.setAsideData != nil && archive.data == nil, "깨진 기록은 지우지 않고 옆에 옮겨 둠")

        let widths = (VillagePlan.buildings.flatMap(\.frames) + VillageResource.allCases.map(\.art.rows))
            .allSatisfy { rows in Set(rows.map(\.count)).count == 1 }
        check.expect(widths, "건물과 자원 도트의 줄 길이가 같음")
        let sameSize = VillagePlan.buildings.allSatisfy { building in
            Set(building.frames.map { [$0.count, $0.first?.count ?? 0] }).count == 1
        }
        check.expect(sameSize, "건물 그림 장마다 크기가 같음")
        let colored = VillagePlan.buildings.allSatisfy { building in
            building.frames.joined().joined().allSatisfy { $0 == "." || building.palette[$0] != nil }
        }
        check.expect(colored, "건물 도트 글자마다 색이 있음")
        let fire = VillagePlan.buildings[0]
        let shown = Set((0..<8).map { fire.art(at: Double($0) * fire.frameTime).id })
        check.expect(fire.frames.count == 4 && shown.count == 4 && fire.art(at: 0).id == fire.art(at: fire.frameTime * 4).id,
                     "모닥불은 네 장을 돌아가며 그림", "\(shown)")
        let hut = VillagePlan.buildings.first { $0.id == "hut" }
        check.expect(hut?.art(at: 5).id == "village.hut", "한 장짜리 건물은 id 그대로")
        // 단계마다 가장 넓은 후보로 셈
        let widest = VillagePlan.stages.map { $0.map(\.size.width).max() ?? 0 }
        let villageWidth = widest.reduce(0, +) + VillageGuide.gap * CGFloat(widest.count - 1)
        check.expect(villageWidth <= 480, "다 지어도 마을 폭 480pt 안", "\(villageWidth)")
    }

    // MARK: - Sources

    private static func sources(_ check: Checker) {
        check.section("마을: 자원이 생기는 때")
        let book = VillageLedger(startedAt: start)
        let together = TogetherSource()
        var wood = 0
        for _ in 0..<30 { wood += together.step(dt: 60, idleSeconds: 0, quiet: false, ledger: book, now: start) }
        check.expect(wood == 1, "사용 중 30분에 목재 1", "\(wood)")
        var away = 0
        for _ in 0..<60 { away += together.step(dt: 60, idleSeconds: 400, quiet: false, ledger: book, now: start) }
        check.expect(away == 0, "자리를 비운 동안은 세지 않음")

        let work = FinishedWorkSource()
        let first = work.hear(.workFinished(session: "s1"), ledger: book, now: start)
        let repeated = work.hear(.workFinished(session: "s1"), ledger: book, now: start.addingTimeInterval(60))
        let other = work.hear(.workFinished(session: "s2"), ledger: book, now: start.addingTimeInterval(60))
        let later = work.hear(.workFinished(session: "s1"), ledger: book, now: start.addingTimeInterval(601))
        check.expect(first == 1 && repeated == 0 && other == 1 && later == 1, "끝낸 일 한 건에 벽돌 1, 같은 세션은 10분에 한 건")
        let stand = StandInBrickSource()
        var standIn = 0
        for _ in 0..<60 { standIn += stand.step(dt: 60, idleSeconds: 0, quiet: false, ledger: book, now: start.addingTimeInterval(day)) }
        check.expect(standIn == 0, "끝낸 일이 있었으면 대체 벽돌 없음")
        for _ in 0..<60 { standIn += stand.step(dt: 60, idleSeconds: 0, quiet: false, ledger: book, now: start.addingTimeInterval(9 * day)) }
        check.expect(standIn == 1, "일주일 넘게 없으면 사용 1시간에 벽돌 1", "\(standIn)")
        check.expect(work.hint(in: .korean, ledger: book, now: start.addingTimeInterval(9 * day)) == "🧱 = 함께한 시간"
                     && work.hint(in: .korean, ledger: book, now: start) == "🧱 = 끝낸 일", "대체 벽돌 동안은 얻는 법도 바뀜")

        let rest = RestSource()
        _ = rest.step(dt: 1, idleSeconds: 400, quiet: false, ledger: book, now: start)
        let back = rest.step(dt: 1, idleSeconds: 0.2, quiet: false, ledger: book, now: start)
        _ = rest.hear(.stretchSuggested, ledger: book, now: start)
        _ = rest.step(dt: 1, idleSeconds: 400, quiet: false, ledger: book, now: start)
        let afterStretch = rest.step(dt: 1, idleSeconds: 0.2, quiet: false, ledger: book, now: start)
        _ = rest.step(dt: 1, idleSeconds: 400, quiet: false, ledger: book, now: start)
        _ = rest.step(dt: 1, idleSeconds: 450, quiet: true, ledger: book, now: start)
        let afterCall = rest.step(dt: 1, idleSeconds: 0.2, quiet: false, ledger: book, now: start)
        check.expect(back == 1 && afterStretch == 2 && afterCall == 0, "5분 넘게 쉬면 꽃 1, 기지개 뒤면 2, 통화 중 쉼은 안 셈",
                     "\(back) \(afterStretch) \(afterCall)")
        check.expect(RaidSource().hear(.raidWon, ledger: book, now: start) == 3, "레이드 승리에 돌 3")
        check.expect(SpareFindSource().hear(.deposited(1), ledger: book, now: start) == 1, "맡긴 물건 하나에 장식 1")
    }

    // MARK: - Guide

    private final class Clock {
        var now: Date
        init(_ now: Date) { self.now = now }
    }

    private static func setup(xs: [CGFloat] = [800]) -> (PetRoster, World, [Pet], Clock) {
        let world = Sim.world()
        let roster = PetRoster(planner: BehaviorPlanner(random: SeededRandomSource(seed: 31)))
        let clock = Clock(start)
        roster.village.now = { clock.now }
        roster.village.use(VillageLedger(startedAt: start))
        let pets = xs.map { x -> Pet in
            let pet = roster.add(appearance: FakeAppearance(), scale: 1.5, in: world)
            pet.position = CGPoint(x: x, y: 80)
            pet.settle(in: world)
            pet.switchTo(IdleBehavior(duration: 999))
            return pet
        }
        return (roster, world, pets, clock)
    }

    private static func run(_ roster: PetRoster, _ world: World, seconds: Double, until stop: (() -> Bool)? = nil) {
        for _ in 0..<Int(seconds * 60) {
            roster.step(dt: Sim.dt, in: world, cursor: nil)
            if let stop, stop() { return }
        }
    }

    private static func guide(_ check: Checker) {
        check.section("마을: 나르기와 안내")
        do {
            let (roster, world, pets, _) = setup(xs: [800, 1400])
            let worker = pets[0]
            roster.village.record(.workFinished(session: "s1"), by: worker)
            run(roster, world, seconds: Sim.dt)
            let area = roster.village.area ?? .zero
            check.expect(roster.village.ledger.total(.brick) == 1, "끝낸 일로 벽돌 1")
            check.expect(area.minX == VillageGuide.margin && area.minY == 80, "주 모니터 바닥 왼쪽 구석", "\(area)")
            check.expect(roster.village.load(of: worker) == .brick && worker.behavior.name == VillageGuide.carryName
                         && worker.speech?.text == "🧱+1", "일한 펫이 🧱+1 하고 벽돌을 이고 감", worker.behavior.name)
            let drawn = roster.village.scenery(pets: roster.pets)
            check.expect(drawn.contains { $0.id == "village.campfire" && $0.behind }
                         && drawn.contains { $0.id == "village.carry.\(worker.id)" && !$0.behind }, "모닥불은 펫 뒤, 인 벽돌은 머리 위에 그림")
            run(roster, world, seconds: 30, until: { roster.village.load(of: worker) == nil })
            check.expect(abs(worker.position.x - area.midX) < 20 && worker.support != nil, "마을까지 걸어가 내려놓음",
                         "\(worker.position.x) vs \(area.midX)")
        }
        do {
            // 바쁜 펫: 일정 알림을 든 채 (확인할 때까지 바쁨)
            let (roster, world, pets, _) = setup(xs: [1500, 300])
            let busy = pets[0]
            busy.announce(ScheduleNotice(topic: "meeting", text: "회의"))
            roster.village.record(.workFinished(session: "s1"), by: busy)
            run(roster, world, seconds: 1)
            check.expect(roster.village.load(of: pets[1]) == nil, "일한 펫이 바쁘면 잠깐 기다림")
            run(roster, world, seconds: VillageGuide.carrierWait)
            check.expect(roster.village.load(of: pets[1]) == .brick, "기다려도 바쁘면 다른 한가한 펫이 나름",
                         "\(busy.behavior.name) \(String(describing: roster.village.load(of: busy))) \(pets[1].behavior.name) \(busy.position.x) \(pets[1].position.x)")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [200, 400, 600, 1200])
            run(roster, world, seconds: Sim.dt)
            let area = roster.village.area ?? .zero
            let point = CGPoint(x: area.midX, y: area.minY + 4)
            check.expect(roster.hasItem(at: point) && roster.fetch(itemAt: point, in: world), "마을을 누를 수 있음")
            run(roster, world, seconds: Sim.dt * 2)
            let first = pets[0].speech?.text
            run(roster, world, seconds: VillageGuide.lineTime)
            let second = pets[1].speech?.text
            run(roster, world, seconds: VillageGuide.lineTime)
            let third = pets[2].speech?.text
            check.expect(first == "다음: 천막" && second == "🪵4" && third == "🪵 = 함께한 시간",
                         "가까운 펫 셋이 차례로 다음 건물, 모자란 양, 얻는 법", "\(first ?? "-") / \(second ?? "-") / \(third ?? "-")")
            check.expect(pets[3].speech == nil, "먼 펫은 끼지 않음")
            check.expect(!roster.hasItem(at: CGPoint(x: area.maxX + 200, y: area.minY + 4)), "마을 밖은 지금처럼 지나감")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [200])
            roster.village.ledger.add(.wood, 4, on: Treasury.day(of: start))
            roster.village.record(.stretchSuggested)
            run(roster, world, seconds: Sim.dt)
            check.expect(roster.village.ledger.built.contains("tent") && pets[0].speech?.text == "천막 완성 🎉",
                         "누적이 넘으면 지어지고 가까운 펫이 축하", pets[0].speech?.text ?? "-")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [800])
            roster.isQuiet = true
            roster.village.record(.raidWon, by: pets[0])
            run(roster, world, seconds: 1)
            check.expect(roster.village.ledger.total(.stone) == 3 && roster.village.load(of: pets[0]) == nil,
                         "통화 중에는 자원만 쌓고 나르지 않음")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [800])
            roster.village.isHidden = true
            roster.village.record(.workFinished(session: "s1"), by: pets[0])
            run(roster, world, seconds: 1)
            check.expect(roster.village.ledger.total(.brick) == 1 && roster.village.area == nil
                         && roster.village.scenery(pets: roster.pets).isEmpty && roster.village.load(of: pets[0]) == nil
                         && pets[0].behavior is IdleBehavior, "숨기면 자원은 쌓이고 그리기, 나르기는 없음, 펫 행동 그대로")
        }
        do {
            let (roster, world, _, _) = setup(xs: [800])
            roster.agents.receive(AgentSignal(kind: .done, source: "claude", processID: 42), from: nil)
            run(roster, world, seconds: Sim.dt * 3)
            check.expect(roster.village.ledger.total(.brick) == 1, "AI 작업 끝남(✅)이 벽돌이 됨")
        }
        do {
            let (roster, world, _, _) = setup(xs: [800])
            roster.village.onRight = true
            run(roster, world, seconds: Sim.dt)
            let area = roster.village.area ?? .zero
            check.expect(area.maxX == Sim.main.frame.maxX - VillageGuide.margin, "오른쪽 구석에 둘 수 있음", "\(area)")
        }
    }

    // MARK: - Menu

    private static func menu(_ check: Checker) {
        check.section("마을: 메뉴")
        let (roster, world, _, clock) = setup(xs: [800])
        let settings = PetSettings(store: JSONFileSettingsStore(fileURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("deskpet-village-\(UUID().uuidString).json")))
        settings.menuLanguage = .korean
        let treasury = Treasury()
        let acorn = ItemCatalog.all[0]
        for _ in 0..<3 { _ = treasury.collect(acorn, on: Treasury.day(of: clock.now)) }
        let archive = VillageMemoryArchive(data: nil)
        let menu = VillageMenu(guide: roster.village, treasury: treasury, store: VillageStore(archive: archive), settings: settings)
        menu.apply()
        let node = menu.menuNode()
        check.expect(node.title == "🏘️ 마을" && node.find("다음: 천막 (🪵0/4)") != nil, "다음 건물과 누적", node.title)
        let line = VillageText.depositLine(acorn, spare: 2, in: .korean)
        check.expect(node.find(line) != nil, "남는 물건 맡기기 항목", line)
        check.expect(menu.perform(.village(.deposit(itemID: acorn.id))) && archive.data != nil, "맡기면 저장")
        run(roster, world, seconds: Sim.dt)
        check.expect(roster.village.ledger.total(.decor) == 1 && roster.village.ledger.deposited(acorn.id) == 1
                     && treasury.count(of: acorn) == 3, "맡긴 물건 하나가 장식 1, 도감 수량은 그대로")
        _ = menu.perform(.village(.toggleHidden))
        check.expect(settings.villageHidden && roster.village.isHidden, "마을 숨기기 저장과 적용")
        check.expect(settings.villageChatter && roster.village.chatters && menu.menuNode().find("마을 수다") != nil, "마을 수다는 기본 켬")
        _ = menu.perform(.village(.toggleChatter))
        check.expect(!settings.villageChatter && !roster.village.chatters, "마을 수다 끄기 저장과 적용")
        check.expect(!menu.perform(.summonMonster), "다른 명령은 넘김")
    }

    // MARK: - Texts

    private static func texts(_ check: Checker) {
        check.section("마을: 문구")
        let book = VillageLedger(startedAt: start)
        var lines: [String] = []
        for language in MenuLanguage.allCases {
            lines.append(VillageText.next(book.nextBuilding, in: language))
            lines.append(VillageText.next(nil, in: language))
            lines.append(VillageText.tomorrow(in: language))
            lines.append(VillageText.progress(book.nextBuilding, ledger: book, in: language))
            lines += VillageResource.allCases.map { VillageText.resourceLine($0, ledger: book, day: "d1", in: language) }
            lines += VillagePlan.buildings.map { VillageText.built($0, in: language) }
            lines += [VillageText.depositMenu(in: language), VillageText.hide(in: language), VillageText.rightCorner(in: language),
                      VillageText.chatter(in: language)]
            lines += VillageResource.allCases.map { VillageText.doneToday($0, in: language) }
            lines.append(VillageText.almost(book.nextBuilding!, .wood, 4, in: language))
            let guide = VillageGuide()
            lines += guide.sources.map { $0.hint(in: language, ledger: book, now: start) }
        }
        check.expect(!lines.contains { $0.contains("·") } && lines.allSatisfy { !$0.isEmpty }, "가운뎃점 없음")
        check.expect(VillageText.next(book.nextBuilding, in: .english) == "Next: Tent", "영어 문구")
        check.expect(VillageText.almost(book.nextBuilding!, .wood, 4, in: .korean) == "천막까지 🪵4"
                     && VillageText.doneToday(.brick, in: .english) == "Bricks done today", "혼잣말과 오늘 몫 끝 문구")
    }

    // MARK: - Stage 2

    /// 늘 확률을 통과하는 난수
    private final class Always: RandomSource {
        func next() -> Double { 0 }
    }

    private static func hat(_ id: String) -> HatKind {
        HatCatalog.all.first { $0.id == id }!
    }

    /// 마을만 한 번에 dt만큼 (펫은 움직이지 않음). 자리를 비운 것으로 쳐 함께한 시간 목재가 끼지 않게 함
    private static func tick(_ roster: PetRoster, _ world: World, _ dt: TimeInterval, quiet: Bool = false,
                             raiding: Bool = false, typing: Double = 0) {
        roster.village.step(dt: dt, pets: roster.pets, world: world, idleSeconds: 400, quiet: quiet, raiding: raiding, typingRate: typing)
    }

    private static func talk(_ check: Checker) {
        check.section("마을 2단계: 혼잣말과 오늘 몫 끝")
        let book = VillageLedger(startedAt: start)
        let limits = book.mayChatter("a", on: "d1") && { book.chattered("a", on: "d1"); return !book.mayChatter("a", on: "d1") }()
        book.chattered("b", on: "d1")
        book.chattered("c", on: "d1")
        check.expect(limits && !book.mayChatter("d", on: "d1") && book.mayChatter("a", on: "d2"), "혼잣말 하루 3번, 같은 말은 하루 한 번, 날이 바뀌면 다시")
        book.add(.stone, 9, on: "d1")
        let owes = book.owesDoneNote(.stone, on: "d1") && !book.owesDoneNote(.wood, on: "d1")
        book.noteDone(.stone, on: "d1")
        check.expect(owes && !book.owesDoneNote(.stone, on: "d1"), "오늘 몫 끝은 상한에 닿은 자원만, 한 번")
        let (old, broken) = VillageLedger.restore(from: Data(#"{"totals":{"wood":3},"built":["campfire"]}"#.utf8))
        check.expect(!broken && old.total(.wood) == 3 && old.mayChatter("a", on: "d1"), "새 칸이 없는 옛 기록도 읽힘")
        check.expect(Loadout(hat: hat("crown")).villageRole == .announcer && Loadout(hat: hat("candy_pin")).villageRole == .resource(.brick)
                     && Loadout(hat: hat("star_hat")).villageRole == nil && Loadout.empty.villageRole == nil, "모자마다 맡는 말")

        do {
            let (roster, world, pets, _) = setup(xs: [300, 900])
            roster.village.random = Always()
            pets[1].hat = hat("flower_crown")
            tick(roster, world, 60 * 14)
            check.expect(pets.allSatisfy { $0.speech == nil }, "켜고 15분 전에는 혼잣말 없음")
            tick(roster, world, 60)
            check.expect(pets[1].speech?.text == "천막까지 🪵4" && pets[0].speech == nil, "목재 담당(꽃 화관)이 남은 양을 말함",
                         "\(pets[0].speech?.text ?? "-") / \(pets[1].speech?.text ?? "-")")
            pets.forEach { $0.clearSpeech() }
            tick(roster, world, 60 * 29)
            check.expect(pets.allSatisfy { $0.speech == nil }, "30분 안에는 다시 말하지 않음", pets.map { $0.speech?.text ?? "-" }.joined(separator: "/"))
            tick(roster, world, 60)
            check.expect(pets.allSatisfy { $0.speech == nil }, "같은 말은 하루 한 번")
            var said = 1
            for _ in 0..<3 {
                roster.village.ledger.add(.wood, 1, on: Treasury.day(of: start))
                pets.forEach { $0.clearSpeech() }
                tick(roster, world, 60 * 31)
                if pets.contains(where: { $0.speech != nil }) { said += 1 }
            }
            check.expect(said == 3, "혼잣말 하루 3번까지", "\(said)")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [300])
            roster.village.random = Always()
            tick(roster, world, 60 * 14)
            tick(roster, world, 60, quiet: true)
            tick(roster, world, 60, raiding: true)
            tick(roster, world, 60, typing: 5)
            let hushed = pets[0].speech == nil
            roster.village.chatters = false
            tick(roster, world, 60)
            let off = pets[0].speech == nil
            roster.village.chatters = true
            tick(roster, world, 60)
            check.expect(hushed && off && pets[0].speech != nil, "통화 중, 레이드 중, 빠른 타이핑 10초 안, 수다 끔이면 혼잣말 없음")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [300, 700])
            pets[0].hat = hat("candy_pin")
            pets[0].switchTo(WalkBehavior(direction: .east, duration: 999))
            for session in 0..<20 { roster.village.record(.workFinished(session: "s\(session)"), by: pets[1]) }
            tick(roster, world, Sim.dt)
            let early = pets[0].speech?.text
            tick(roster, world, VillageGuide.lineTime)
            check.expect(roster.village.ledger.total(.brick) == 20 && early == nil && pets[0].speech?.text == "오늘 벽돌 끝",
                         "하루 몫을 채우면 3초 뒤 벽돌 담당(사탕 핀)이 오늘 벽돌 끝", pets[0].speech?.text ?? "-")
            pets[0].clearSpeech()
            roster.village.record(.workFinished(session: "more"), by: pets[1])
            tick(roster, world, VillageGuide.lineTime + 1)
            check.expect(pets[0].speech == nil, "오늘 몫 끝은 자원마다 하루 한 번")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [300])
            roster.village.chatters = false
            roster.village.record(.raidWon, by: pets[0])
            roster.village.record(.raidWon, by: pets[0])
            roster.village.record(.raidWon, by: pets[0])
            tick(roster, world, Sim.dt)
            tick(roster, world, VillageGuide.lineTime + 1)
            check.expect(pets[0].speech?.text != "오늘 돌 끝", "마을 수다를 끄면 오늘 몫 끝 없음")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [200, 400, 600])
            pets[2].hat = hat("crown")
            pets[1].hat = hat("flower_crown")
            run(roster, world, seconds: Sim.dt)
            let area = roster.village.area ?? .zero
            _ = roster.fetch(itemAt: CGPoint(x: area.midX, y: area.minY + 4), in: world)
            run(roster, world, seconds: Sim.dt * 2)
            let first = pets[2].speech?.text
            run(roster, world, seconds: VillageGuide.lineTime * 2)
            check.expect(first == "다음: 천막" && pets[1].speech?.text == "🪵 = 함께한 시간",
                         "마을을 누르면 첫 줄은 대장(왕관), 얻는 법은 그 자원 담당", "\(first ?? "-") / \(pets[1].speech?.text ?? "-")")
        }
    }

    private static func celebration(_ check: Checker) {
        check.section("마을 2단계: 완성 축하 춤")
        do {
            let (roster, world, pets, _) = setup(xs: [150, 300, 1400])
            pets[1].hat = hat("crown")
            roster.village.ledger.add(.wood, 4, on: Treasury.day(of: start))
            roster.village.record(.stretchSuggested)
            run(roster, world, seconds: Sim.dt)
            let lead = pets[1].speech?.text
            let quietOther = pets[0].speech == nil
            run(roster, world, seconds: VillageGuide.cheerDelay)
            check.expect(lead == "천막 완성 🎉" && quietOther && pets[0].speech?.text == "♪" && pets[2].speech == nil,
                         "대장이 완성을 알리고 곁의 펫은 1초 뒤 ♪, 먼 펫은 그대로", "\(lead ?? "-") / \(pets[0].speech?.text ?? "-")")
            var danced: [String: CGFloat] = [:]
            for _ in 0..<Int(10 / Sim.dt) {
                roster.step(dt: Sim.dt, in: world, cursor: nil)
                for pet in pets where pet.behavior.name == "dancing" && danced[pet.id] == nil { danced[pet.id] = pet.position.x }
            }
            let area = roster.village.area ?? .zero
            check.expect(Set(danced.keys) == [pets[0].id, pets[1].id] && danced.values.allSatisfy { abs($0 - area.midX) < 60 },
                         "곁의 한가한 펫은 마을까지 와서 춤춤", "\(danced) mid \(area.midX)")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [150])
            roster.village.ledger.add(.wood, 4, on: Treasury.day(of: start))
            roster.village.record(.stretchSuggested)
            tick(roster, world, Sim.dt, raiding: true)
            check.expect(pets[0].speech?.text == "천막 완성 🎉" && pets[0].behavior is IdleBehavior, "레이드 중에는 말만, 춤 없음")
        }
    }

    private static func beds(_ check: Checker) {
        check.section("마을 2단계: 잠자리와 꽃밭")
        let today = Treasury.day(of: start)
        do {
            let (roster, world, pets, _) = setup(xs: [500, 600, 700, 800, 900, 1000, 1100])
            let book = roster.village.ledger
            book.add(.wood, 16, on: today)
            book.add(.brick, 8, on: today)
            roster.village.record(.stretchSuggested)
            run(roster, world, seconds: Sim.dt)
            check.expect(book.built == ["campfire", "tent", "hut"], "천막과 오두막을 지음", "\(book.built)")
            pets.forEach { $0.clearSpeech() }
            pets.forEach { $0.switchTo(IdleBehavior(duration: 0.05)) }
            var asleep = false
            for _ in 0..<Int(120 / Sim.dt) {
                roster.step(dt: Sim.dt, in: world, cursor: nil, idleSeconds: 400)
                asleep = pets.allSatisfy { ($0.behavior as? BedtimeBehavior)?.isAsleep == true }
                if asleep { break }
            }
            let places = pets.compactMap { ($0.behavior as? BedtimeBehavior)?.bed.place }
            check.expect(asleep && places.filter { $0 == "hut" }.count == 3 && places.filter { $0 == "tent" }.count == 1
                         && places.filter { $0 == "campfire" }.count == 3, "잠들 때 오두막 3, 천막 1, 나머지 모닥불 곁",
                         "\(places) \(pets.map { "\(Int($0.position.x)) \($0.behavior.name)" })")
            let inside = pets.filter { ($0.behavior as? BedtimeBehavior)?.bed.isInside == true }
            let outside = pets.filter { ($0.behavior as? BedtimeBehavior)?.bed.isInside == false }
            check.expect(inside.allSatisfy { $0.opacity == 0 && !$0.isTangible } && outside.allSatisfy { $0.opacity == 1 },
                         "안에서 자는 펫은 보이지 않고 모닥불 곁 펫은 보임")
            let drawn = roster.village.scenery(pets: roster.pets).map(\.id)
            check.expect(drawn.contains("village.zzz.hut") && drawn.contains("village.zzz.tent") && !drawn.contains("village.zzz.campfire"),
                         "오두막과 천막 지붕 위 Zzz", "\(drawn)")
            let fireXs = outside.map(\.position.x).sorted()
            check.expect(Set(fireXs.map { Int($0) }).count == 3 && outside.allSatisfy { $0.support != nil }, "모닥불 곁 펫은 겹치지 않음", "\(fireXs)")
            roster.step(dt: Sim.dt, in: world, cursor: nil, idleSeconds: 0)
            check.expect(pets.allSatisfy { !($0.behavior is BedtimeBehavior) && $0.opacity == 1 }, "입력이 오면 모두 깨어 보임")
            run(roster, world, seconds: 3)
            check.expect(pets.allSatisfy { $0.position.y >= 80 && $0.opacity == 1 && !$0.isLost(in: world) },
                         "깬 펫은 보이고 바닥 아래로 빠지지 않음 (탑, 장난은 평소대로)",
                         "\(pets.map { "\(Int($0.position.x)),\(Int($0.position.y)) \($0.behavior.name)" })")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [1300])
            run(roster, world, seconds: Sim.dt)
            pets[0].switchTo(IdleBehavior(duration: 0.05))
            for _ in 0..<Int(2 / Sim.dt) { roster.step(dt: Sim.dt, in: world, cursor: nil, idleSeconds: 400) }
            let walking = pets[0].behavior is BedtimeBehavior && !((pets[0].behavior as? BedtimeBehavior)?.isAsleep ?? true)
            roster.step(dt: Sim.dt, in: world, cursor: nil, idleSeconds: 0)
            check.expect(walking && !(pets[0].behavior is BedtimeBehavior) && pets[0].speech != nil, "모닥불로 걷다가 입력이 오면 그 자리에서 깸")
        }
        do {
            let second = ScreenArea(id: 2, name: "Side", frame: CGRect(x: 1600, y: 0, width: 1200, height: 900),
                                    visibleFrame: CGRect(x: 1600, y: 0, width: 1200, height: 900), backingScale: 2)
            let world = Sim.world(screens: [Sim.main, second])
            let roster = PetRoster(planner: BehaviorPlanner(random: SeededRandomSource(seed: 31)))
            roster.village.use(VillageLedger(startedAt: start))
            let pet = roster.add(appearance: FakeAppearance(), scale: 1.5, in: world)
            pet.position = CGPoint(x: 2000, y: 10)
            pet.settle(in: world)
            roster.village.step(dt: Sim.dt, pets: roster.pets, world: world, idleSeconds: 0, quiet: false)
            check.expect(roster.village.bed(for: pet) == nil, "다른 모니터 펫은 그 자리에서 잠")
            let (hiddenRoster, hiddenWorld, hiddenPets, _) = setup(xs: [500])
            hiddenRoster.village.isHidden = true
            tick(hiddenRoster, hiddenWorld, Sim.dt)
            check.expect(hiddenRoster.village.bed(for: hiddenPets[0]) == nil, "마을을 숨기면 그 자리에서 잠")
        }
        do {
            let (roster, world, pets, _) = setup(xs: [400, 1400])
            let book = roster.village.ledger
            book.add(.wood, 16, on: today)
            book.add(.brick, 8, on: today)
            book.add(.flower, 6, on: today)
            book.add(.decor, 5, on: today)
            book.add(.wood, 8, on: "d2")
            book.add(.flower, 4, on: "d2")
            tick(roster, world, Sim.dt)
            check.expect(book.built.contains("garden"), "꽃밭을 지음", "\(book.built)")
            let spot = roster.village.restSpot(for: pets[0])
            check.expect(spot != nil && roster.village.restSpot(for: pets[1]) == nil, "꽃밭 300pt 안의 펫만 꽃밭에서 쉼")
            let planner = BehaviorPlanner(random: SeededRandomSource(seed: 5))
            var context = PetContext(cursor: nil, planner: planner, idleSeconds: 0)
            context.places = roster.village
            let rested = (0..<200).contains { _ in planner.next(after: pets[0], in: world, context: context).name == "toRestSpot" }
            check.expect(rested, "지쳐 쉬기를 고르면 꽃밭까지 걸어감")
        }
    }

    // MARK: - Stage 3a

    /// 일터 직전까지 (꽃밭까지 짓고 일터 기준의 벽돌만 모자람). 벽돌은 그 갈래로
    private static func readyForWorkshop(_ book: VillageLedger, library: Int, forge: Int) {
        for index in 0..<4 {
            book.add(.wood, 16, on: "w\(index)")
            book.add(.flower, 6, on: "w\(index)")
            book.add(.decor, 5, on: "w\(index)")
        }
        var left = (library: library, forge: forge)
        var index = 0
        while left.library + left.forge > 0 {
            let lib = min(left.library, 10), forge = min(left.forge, 20 - lib)
            book.add(.brick, lib, on: "b\(index)", branch: .library)
            book.add(.brick, forge, on: "b\(index)", branch: .forge)
            left = (left.library - lib, left.forge - forge)
            index += 1
        }
    }

    private static func workshop(_ check: Checker) {
        check.section("마을 3a단계: 일터 갈래와 일하러 가기")
        let lean = VillageLedger(startedAt: start)
        check.expect(lean.leaning == .forge, "끝낸 일도 갈래도 없으면 대장간 쪽")
        lean.workFinished(at: start)
        check.expect(lean.leaning == .library, "갈래 칸이 없어도 끝낸 일이 있었으면 서고 쪽")
        lean.add(.brick, 3, on: "d1", branch: .forge)
        lean.add(.brick, 2, on: "d1", branch: .library)
        check.expect(lean.leaning == .forge && lean.bricks(from: .forge) == 3, "갈래 누적이 많은 쪽")
        lean.add(.brick, 1, on: "d1", branch: .library)
        check.expect(lean.leaning == .library, "같으면 서고")
        lean.add(.brick, 30, on: "d1", branch: .forge)
        check.expect(lean.bricks(from: .forge) == 17 && lean.total(.brick) == 20, "갈래도 하루 상한 안에서 실제로 더한 만큼만",
                     "\(lean.bricks(from: .forge))")

        let library = VillageLedger(startedAt: start)
        readyForWorkshop(library, library: 40, forge: 19)
        library.buildReady()
        check.expect(library.built == ["campfire", "tent", "hut", "garden"] && library.nextBuilding?.id == "library",
                     "꽃밭 다음은 기운 갈래의 일터 (서고)", "\(library.built) \(String(describing: library.nextBuilding?.id))")
        check.expect(VillageText.progress(library.nextBuilding, ledger: library, in: .korean).contains("서고"), "메뉴도 기운 쪽 이름")
        library.add(.brick, 1, on: "x1", branch: .forge)
        check.expect(library.buildReady().map(\.id) == ["library"], "기준을 넘으면 서고를 지음")
        library.add(.brick, 20, on: "x2", branch: .forge)
        library.add(.brick, 20, on: "x3", branch: .forge)
        library.buildReady()
        check.expect(library.leaning == .forge && library.buildings.map(\.id).contains("library")
                     && !library.built.contains("forge") && library.nextBuilding == nil, "지은 뒤에는 갈래가 바뀌어도 그대로")
        let (again, broken) = VillageLedger.restore(from: library.encoded())
        check.expect(!broken && again.bricks(from: .forge) == library.bricks(from: .forge) && again.built == library.built,
                     "갈래 누적도 저장됨")
        let (old, oldBroken) = VillageLedger.restore(from: Data(#"{"totals":{"brick":3},"built":["campfire"],"lastWorkAt":1}"#.utf8))
        check.expect(!oldBroken && old.bricks(from: .library) == 0 && old.leaning == .library, "갈래 칸이 없는 옛 기록도 읽힘")

        let forge = VillageLedger(startedAt: start)
        readyForWorkshop(forge, library: 20, forge: 40)
        check.expect(forge.buildReady().last?.id == "forge", "대체 벽돌 쪽이 많으면 대장간", "\(forge.built)")
        check.expect(VillageGuide().sources.filter { $0.resource == .brick }.map { $0.branch } == [.library, .forge],
                     "끝낸 일은 서고, 대체 벽돌은 대장간 갈래")

        check.expect(VillageText.given(3, in: .korean) == " (맡김 3)" && VillageText.given(2, in: .english) == " (given 2)"
                     && VillageText.given(0, in: .korean).isEmpty, "도감 물건 줄 끝의 맡긴 수")

        // 일하러 가기
        do {
            let (roster, world, pets, _) = setup(xs: [700, 1100])
            roster.village.use(forge)
            pets[1].hat = hat("candy_pin")
            func use(_ minutes: Double, quiet: Bool = false) {
                for _ in 0..<Int(minutes) {
                    roster.village.step(dt: 60, pets: roster.pets, world: world, idleSeconds: 0, quiet: quiet)
                    if pets.contains(where: { $0.behavior.name == VillageGuide.workName || $0.behavior is WorkshopBehavior }) { return }
                }
            }
            let bricks = forge.total(.brick)
            use(29)
            check.expect(pets.allSatisfy { $0.behavior is IdleBehavior }, "30분 전에는 일하러 가지 않음")
            use(5, quiet: true)
            check.expect(pets.allSatisfy { $0.behavior is IdleBehavior }, "통화 중에는 가지 않음 (사용 시간도 세지 않음)")
            use(2)
            let worker = pets.first { $0.behavior.name == VillageGuide.workName }
            check.expect(worker === pets[1], "🧱 담당 모자 펫이 일하러 감", "\(pets.map(\.behavior.name))")
            run(roster, world, seconds: 30) { pets[1].behavior is WorkshopBehavior }
            let shop = roster.village.scenery(pets: roster.pets).first { $0.id == "village.forge" }
            let job = pets[1].behavior as? WorkshopBehavior
            let gap: CGFloat = shop.map { abs(pets[1].position.x - $0.rect.midX) } ?? 999
            check.expect(job?.branch == VillageBranch.forge && gap < 16,
                         "대장간 앞에 도착해 일함", "\(pets[1].position.x) \(String(describing: shop?.rect))")
            check.expect(job?.animation == AnimationKind.idle, "공격 칸이 없는 스킨은 대기 칸으로 일함")
            check.expect(roster.village.scenery(pets: roster.pets).contains { $0.id == "village.work.\(pets[1].id)" }, "펫 앞에 불티")
            run(roster, world, seconds: WorkshopBehavior.workTime + 1)
            check.expect(!(pets[1].behavior is WorkshopBehavior) && pets[1].support != nil, "10초 일하고 바닥에서 평소처럼 놂")
            check.expect(forge.total(.brick) == bricks, "일하러 가도 자원은 늘지 않음")
        }
    }
}

/// This object is responsible for keeping village bytes in memory for checks, with bytes that can be preset.
final class VillageMemoryArchive: TreasuryArchive {
    private(set) var data: Data?
    private(set) var setAsideData: Data?

    init(data: Data?) {
        self.data = data
    }

    func loadData() -> Data? { data }
    func save(_ data: Data) { self.data = data }

    func setAside(_ data: Data) {
        setAsideData = data
        self.data = nil
    }
}
