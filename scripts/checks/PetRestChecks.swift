import Foundation

/// This object is responsible for checking resting pets: which records are kept when a pet leaves the desktop,
/// that calling it back restores the same pet, that records survive lost settings or missing skins,
/// and that only a confirmed release erases one.
enum PetRestChecks {
    static func run(_ check: Checker, skinsDirectory: URL) {
        records(check)
        let library = SkinLibrary(directory: skinsDirectory, loader: DecodedFrame.load)
        roundTrip(check, library: library)
        limits(check, library: library)
        lostSettings(check, library: library, skinsDirectory: skinsDirectory)
    }

    /// 이름까지 지은 Lv.6 펫의 기록
    private static func grown(_ box: Treasury, _ id: String) {
        let acorn = ItemCatalog.item("acorn")!
        for _ in 0..<5 { box.collect(acorn, on: "2026-12-01") }
        for _ in 0..<80 { box.award(.pickup, to: id, on: "2026-12-01") }
        box.rename(id, to: "나비")
        box.hold(acorn, for: id)
        box.wear(HatCatalog.hat("acorn_cap"), on: id)
    }

    private static func records(_ check: Checker) {
        check.section("쉬는 펫: 기록")
        let box = Treasury()
        grown(box, "a")
        box.award(.greet, to: "b", on: "2026-12-01")
        box.award(.together, to: "c", on: "2026-12-01")
        box.award(.together, to: "c", on: "2026-12-01")
        let first = box.settle(residents: ["a": "Froggy", "b": "Bolt", "c": "Nabi"], on: "2026-12-01")
        check.expect(first && box.restingPets.isEmpty, "화면에 있으면 쉬는 펫이 아님")
        check.expect(!box.settle(residents: ["a": "Froggy", "b": "Bolt", "c": "Nabi"], on: "2026-12-02"), "바뀐 것이 없으면 저장할 일 없음")
        check.expect(!box.release("a") && box.level(of: "a") == 6, "화면에 있는 펫은 완전히 보낼 수 없음")

        box.settle(residents: ["c": "Nabi"], on: "2026-12-03")
        check.expect(box.restingPets == [RestingPet(keeperID: "a", look: "Froggy", name: "나비", hearts: 160, since: "2026-12-03")],
                     "빠진 펫은 캐릭터와 기록을 가지고 쉬고, 인사만 한 펫은 남기지 않음", "\(box.restingPets)")
        box.settle(residents: ["d": "Bolt"], on: "2026-12-05")
        check.expect(box.restingPets.map(\.keeperID) == ["c", "a"], "최근에 쉬러 간 펫부터, ❤️ 2면 남김", "\(box.restingPets.map(\.keeperID))")
        check.expect(box.restingPet("a")?.since == "2026-12-03", "쉬러 간 날은 그대로")

        let (back, broken) = Treasury.restore(from: box.encoded())
        check.expect(!broken && back.restingPets == box.restingPets && back.hat(of: "a")?.id == "acorn_cap", "저장했다 읽어도 쉬는 펫이 남음")
        let old = Data(#"{"version":1,"items":{},"firstFound":{},"pets":{"q":{"hearts":42}}}"#.utf8)
        let upgraded = Treasury.restore(from: old).treasury
        check.expect(upgraded.hearts(of: "q") == 42 && upgraded.restingPets.isEmpty, "1.4 저장(캐릭터와 쉬러 간 날 없음)도 읽음")

        back.reset()
        check.expect(back.total == 0 && back.hearts(of: "a") == 160 && back.name(of: "a") == "나비"
                     && back.hat(of: "a") == nil && back.held(of: "a") == nil, "도감 초기화: ❤️와 이름은 남고 모자와 손 소품은 비움")
        check.expect(back.release("a") && back.restingPet("a") == nil && back.hearts(of: "a") == 0 && back.restingPet("c") != nil,
                     "완전히 보내면 그 펫만 지워짐")
    }

    /// This object is responsible for the lineup, collection and saved bytes a menu check works with.
    private final class Desk {
        let roster = PetRoster()
        let settings: PetSettings
        let archive: MemoryTreasuryArchive
        let dialogs = ScriptedDialogs()
        let treasury: Treasury
        let lineup: PetLineup<DecodedFrame>
        let collection: CollectionMenu

        init(library: SkinLibrary<DecodedFrame>, skins: [String], archive: MemoryTreasuryArchive = MemoryTreasuryArchive(),
             settings: PetSettings? = nil) {
            self.archive = archive
            self.settings = settings ?? PetSettings(store: JSONFileSettingsStore(fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("deskpet-rest-\(UUID().uuidString).json")))
            self.settings.menuLanguage = .korean
            if settings == nil { self.settings.petSkins = skins }
            let store = TreasuryStore(archive: archive)
            treasury = store.load()
            roster.affection.treasury = treasury
            let world = Sim.world()
            lineup = PetLineup(library: library, roster: roster, settings: self.settings) { world }
            collection = CollectionMenu(treasury: treasury, store: store, roster: roster, dialogs: dialogs) { .korean }
            lineup.keepRecords(in: collection)
            lineup.onChange = { [weak collection] in collection?.syncPets() }
            lineup.restore()
            collection.syncPets()
        }

        func perform(_ command: MenuCommand) {
            _ = lineup.perform(command) || collection.perform(command)
        }

        var addMenu: MenuNode? { lineup.statusMenuNodes().find(MenuText.addPet.text(in: .korean)) }
    }

    private static func roundTrip(_ check: Checker, library: SkinLibrary<DecodedFrame>) {
        check.section("쉬는 펫: 보내고 다시 부르기")
        let desk = Desk(library: library, skins: ["Nabi", "Bolt"])
        let pet = desk.roster.residents[1]
        guard let id = pet.keeperID else { return check.expect(false, "펫 ID 있음") }
        check.expect(desk.addMenu?.find(MenuText.recallTitle.text(in: .korean)) == nil, "쉬는 펫이 없으면 다시 부르기 묶음 없음")
        grown(desk.treasury, id)
        desk.collection.syncPets()

        desk.perform(.restPet(petID: pet.id))
        check.expect(desk.roster.residents.count == 1 && desk.settings.petIDs.count == 1 && desk.dialogs.confirms == 0,
                     "Lv.6 펫도 확인 창 없이 쉬러 감")
        let label = "나비, Bolt, ❤️ Lv.6"
        check.expect(desk.addMenu?.find(label)?.kind == .command(.recall(keeperID: id)), "펫 추가 메뉴 맨 위에 쉬는 펫")
        let records = desk.collection.menuNode().find(MenuText.petRecords.text(in: .korean))
        check.expect(records?.find("함께 있는 펫 1") != nil && records?.find("쉬는 펫 1") != nil
                     && records?.find(label)?.find(MenuText.release.text(in: .korean))?.kind == .command(.release(keeperID: id)),
                     "도감 ▸ 펫 기록에 함께 있는 펫과 쉬는 펫")

        // 앱을 껐다 켠 뒤에 부름
        let later = Desk(library: library, skins: [], archive: desk.archive, settings: desk.settings)
        check.expect(later.roster.residents.count == 1 && later.treasury.restingPets.map(\.keeperID) == [id], "다시 켜도 쉬는 펫이 남음")
        later.perform(.recall(keeperID: id))
        let back = later.roster.residents.last
        check.expect(back?.keeperID == id && back?.appearance.name == "Bolt" && back?.level == 6 && back?.nickname == "나비"
                     && back?.hat?.id == "acorn_cap" && back?.heldItem?.id == "acorn", "같은 캐릭터, 레벨, 이름, 모자, 손 소품으로 돌아옴")
        check.expect(later.treasury.restingPets.isEmpty && later.settings.petIDs.last == id, "돌아오면 쉬는 펫이 아니고 구성에 저장")
        later.perform(.recall(keeperID: id))
        check.expect(later.roster.residents.count == 2, "화면에 있는 펫은 다시 불러도 늘지 않음")

        for _ in 0..<20 { later.treasury.award(.pokes, to: id, on: "today") }
        let hearts = later.treasury.hearts(of: id)
        later.perform(.restLast)
        later.perform(.recall(keeperID: id))
        later.treasury.award(.pokes, to: id, on: "today")
        check.expect(later.treasury.hearts(of: id) == hearts, "뺐다 불러도 하루 상한이 다시 열리지 않음")
        later.perform(.restLast)
        later.perform(.restLast)
        check.expect(later.roster.residents.count == 1, "마지막 한 마리는 남김")

        later.dialogs.answer = false
        later.perform(.release(keeperID: id))
        check.expect(later.dialogs.confirms == 1 && later.treasury.restingPet(id) != nil
                     && later.dialogs.lastConfirm?.title.contains(label) == true, "완전히 보내기는 누구인지 보여 주고, 취소하면 그대로")
        later.dialogs.answer = true
        later.perform(.release(keeperID: id))
        check.expect(later.treasury.restingPets.isEmpty
                     && Treasury.restore(from: later.archive.data).treasury.hearts(of: id) == 0, "확인하면 저장에서도 지움")
        if let here = later.roster.residents.first?.keeperID {
            later.perform(.release(keeperID: here))
            check.expect(later.dialogs.confirms == 2, "화면에 있는 펫은 묻지도 지우지도 않음")
        }
    }

    private static func limits(_ check: Checker, library: SkinLibrary<DecodedFrame>) {
        check.section("쉬는 펫: 자리와 없는 캐릭터")
        let desk = Desk(library: library, skins: Array(repeating: "Nabi", count: PetRoster.maxResidents))
        guard let last = desk.roster.residents.last, let id = last.keeperID else { return check.expect(false, "펫 10마리") }
        grown(desk.treasury, id)
        desk.perform(.restLast)
        desk.perform(.addPet(skin: "Bolt"))
        check.expect(desk.roster.residents.count == PetRoster.maxResidents && !desk.roster.hasRoom, "빈자리에 새 펫을 넣어 가득 참")
        let label = "나비, Nabi, ❤️ Lv.6"
        check.expect(desk.addMenu?.find(label)?.enabled == false && desk.addMenu?.find("펫 10마리가 다 참") != nil, "가득 차면 흐리게 하고 이유를 보임")
        desk.perform(.recall(keeperID: id))
        check.expect(desk.roster.residents.count == PetRoster.maxResidents && desk.treasury.restingPet(id) != nil, "가득 차면 부르지 못하고 계속 쉼")

        let saved = Data(#"{"version":1,"items":{},"firstFound":{},"pets":{"gone":{"hearts":42,"look":"NoSuchSkin","restedOn":"2026-12-01"},"plain":{"hearts":20,"restedOn":"2026-12-02"}}}"#.utf8)
        let archive = MemoryTreasuryArchive()
        archive.save(saved)
        let other = Desk(library: library, skins: ["Nabi"], archive: archive)
        check.expect(other.addMenu?.find("펫, ❤️ Lv.2") != nil, "캐릭터를 모르는 기록도 보임")
        other.perform(.recall(keeperID: "gone"))
        check.expect(other.roster.residents.last?.keeperID == "gone" && other.roster.residents.last?.level == 3, "없는 캐릭터는 기본 캐릭터로 돌아옴")
    }

    private static func lostSettings(_ check: Checker, library: SkinLibrary<DecodedFrame>, skinsDirectory: URL) {
        check.section("쉬는 펫: 설정이나 캐릭터를 잃었을 때")
        let desk = Desk(library: library, skins: ["Nabi", "Bolt"])
        let ids = desk.settings.petIDs
        ids.forEach { grown(desk.treasury, $0) }
        desk.collection.syncPets()
        desk.archive.save(desk.treasury.encoded())

        // 캐릭터 폴더를 못 찾은 채 켜짐
        let empty = SkinLibrary(directory: skinsDirectory.appendingPathComponent("no-such-folder"), loader: DecodedFrame.load)
        let blind = Desk(library: empty, skins: [], archive: desk.archive, settings: desk.settings)
        check.expect(blind.roster.residents.isEmpty && blind.treasury.restingPets.count == 2 && blind.settings.petIDs == ids,
                     "캐릭터가 하나도 없어도 기록과 펫 구성은 그대로")
        let healed = Desk(library: library, skins: [], archive: desk.archive, settings: desk.settings)
        check.expect(healed.roster.residents.map(\.keeperID) == ids && healed.roster.residents.allSatisfy { $0.level == 6 }
                     && healed.treasury.restingPets.isEmpty, "다음에 제대로 켜지면 같은 펫으로 돌아옴")

        // 설정만 비었음
        let fresh = Desk(library: library, skins: [], archive: desk.archive)
        check.expect(Set(fresh.treasury.restingPets.map(\.keeperID)) == Set(ids), "설정이 비어도 기록은 쉬는 펫으로 남음")
    }
}
