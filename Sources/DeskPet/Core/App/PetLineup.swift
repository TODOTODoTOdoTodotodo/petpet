import Foundation

/// This object is responsible for which character each pet wears: restoring the saved lineup at launch,
/// adding and restyling individual pets, sending them to rest and calling them back, remembering the result, and
/// offering those choices as menu data (the status menu's pet submenus and a pet's own right-click menu).
/// `Frame` is the platform texture the skins were loaded with.
final class PetLineup<Frame>: MenuCommandHandler {
    private let library: SkinLibrary<Frame>
    private let roster: PetRoster
    private let settings: PetSettings
    private let world: () -> World
    private var messengerCursor = 0
    /// 구성이 바뀌어 메뉴를 다시 그려야 할 때
    var onChange: (() -> Void)?
    /// 펫 메뉴에 넣을 모자·손 소품·이름 항목 (도감 쪽이 만듦)
    var petMenuItems: ((Pet) -> [MenuNode])?
    /// 펫 메뉴 머리줄 (이름·캐릭터·레벨)
    var petLabel: ((Pet) -> String)?
    /// 펫 추가 메뉴 맨 위에 넣을 쉬는 펫 항목
    var restingItems: (() -> [MenuNode])?
    /// 그 ID의 쉬는 펫 (없으면 nil)
    var restingPet: ((String) -> RestingPet?)?

    init(library: SkinLibrary<Frame>, roster: PetRoster, settings: PetSettings, world: @escaping () -> World) {
        self.library = library
        self.roster = roster
        self.settings = settings
        self.world = world
    }

    /// 저장된 펫별 캐릭터로 펫을 만듦 (없는 캐릭터는 기본 캐릭터로). 한 마리씩 메뉴바 밑에서 보는 창 위로 떨어짐
    func restore() {
        // 캐릭터를 하나도 못 읽었으면 저장된 구성을 건드리지 않음 (다음에 같은 펫으로 돌아오게)
        guard !library.names.isEmpty else { return }
        let skins = settings.petSkins.compactMap(library.skin(named:))
        let ids = KeeperIDs.aligned(settings.petIDs, count: skins.count)
        for (order, skin) in skins.enumerated() {
            roster.add(appearance: skin, scale: settings.scale, in: world(), entrance: .startup(order: order)).keeperID = ids[order]
        }
        settings.petIDs = ids
    }

    /// 전령 캐릭터: 기본 펫들이 입지 않은 캐릭터를 돌아가며 (모두 쓰고 있으면 전체에서)
    func nextMessengerLook() -> PetAppearance? {
        let worn = Set(roster.residents.map(\.appearance.name))
        let others = library.names.filter { !worn.contains($0) }
        let names = others.isEmpty ? library.names : others
        guard !names.isEmpty else { return nil }
        defer { messengerCursor += 1 }
        return library.skins[names[messengerCursor % names.count]]
    }

    // MARK: - Menus

    /// 메뉴바 메뉴에 넣을 항목들
    func statusMenuNodes() -> [MenuNode] {
        let language = settings.menuLanguage
        let residents = roster.residents
        let pets = residents.map { pet in MenuNode.submenu(label(of: pet), petMenu(for: pet, withTitle: false)) }
        let resting = restingItems?() ?? []
        let add = (resting.isEmpty ? [] : resting + [.separator]) + library.names.map { MenuNode.command($0, .addPet(skin: $0)) }
        let everyone = library.names.map { name in
            MenuNode.command(name, .restyleAll(skin: name),
                             checked: !residents.isEmpty && residents.allSatisfy { $0.appearance.name == name })
        }
        return [
            .submenu(MenuText.pets.text(in: language), pets),
            .submenu(MenuText.addPet.text(in: language), add),
            .command(MenuText.addAnotherPet.text(in: language), .addVariety, key: "a"),
            .command(MenuText.restOne.text(in: language), .restLast, key: "r"),
            .submenu(MenuText.allPetsAs.text(in: language), everyone),
        ]
    }

    /// 펫 하나의 메뉴 (우클릭 또는 Pets 하위 메뉴)
    func petMenu(for pet: Pet, withTitle: Bool = true) -> [MenuNode] {
        var nodes: [MenuNode] = withTitle ? [.heading(label(of: pet)), .separator] : []
        nodes += library.names.map { name in
            MenuNode.command(name, .restylePet(petID: pet.id, skin: name), checked: pet.appearance.name == name)
        }
        if let extras = petMenuItems?(pet), !extras.isEmpty {
            nodes += [.separator] + extras
        }
        if pet.role == .resident {
            nodes += [.separator, .command(MenuText.restThisPet.text(in: settings.menuLanguage), .restPet(petID: pet.id),
                                           enabled: roster.residents.count > 1)]
        }
        return nodes
    }

    private func label(of pet: Pet) -> String {
        petLabel?(pet) ?? "\(pet.id) · \(pet.appearance.name)"
    }

    // MARK: - Commands

    func perform(_ command: MenuCommand) -> Bool {
        switch command {
        case .restylePet(let petID, let name):
            guard let pet = roster.pet(withID: petID), let skin = library.skin(named: name) else { return true }
            roster.restyle(pet, as: skin)
            changed()
        case .restyleAll(let name):
            guard let skin = library.skin(named: name) else { return true }
            roster.restyle(skin)
            changed()
        case .addPet(let name):
            if let skin = library.skin(named: name) { add(skin) }
        case .addVariety:
            addVariety()
        case .restPet(let petID):
            guard let pet = roster.pet(withID: petID), roster.remove(pet) else { return true }
            changed()
        case .restLast:
            guard let last = roster.residents.last, roster.remove(last) else { return true }
            changed()
        case .recall(let keeperID):
            // 없어진 캐릭터면 기본 캐릭터로 나옴
            guard let resting = restingPet?(keeperID), let skin = library.skin(named: resting.look) else { return true }
            add(skin, keeperID: keeperID)
        default:
            return false
        }
        return true
    }

    /// 아직 없는 캐릭터를 우선해 한 마리 추가
    private func addVariety() {
        let worn = roster.residents.map(\.appearance.name)
        let fresh = library.names.first { !worn.contains($0) }
        let leastUsed = library.names.min { name, other in worn.filter { $0 == name }.count < worn.filter { $0 == other }.count }
        guard let skin = library.skin(named: fresh ?? leastUsed) else { return }
        add(skin)
    }

    /// keeperID: 쉬던 펫이면 그 ID (기록이 이어짐), 새 펫이면 새 ID
    private func add(_ skin: PetSkin<Frame>, keeperID: String = UUID().uuidString) {
        guard roster.hasRoom else { return }
        // 새 펫도 보는 창 위로 떨어짐 (자리는 기존 펫 수만큼 벌림)
        roster.add(appearance: skin, scale: settings.scale, in: world(),
                   entrance: EntranceBehavior(order: roster.residents.count, delay: 0)).keeperID = keeperID
        changed()
    }

    private func changed() {
        settings.petSkins = roster.residents.map(\.appearance.name)
        settings.petIDs = roster.residents.map { $0.keeperID ?? UUID().uuidString }
        onChange?()
    }
}

extension PetLineup {
    /// 펫 메뉴와 다시 부르기를 도감의 펫 기록과 이음 (맥, 윈도우, 검사가 같은 연결을 씀)
    func keepRecords(in collection: CollectionMenu) {
        petMenuItems = { [weak collection] pet in collection?.menuNodes(for: pet) ?? [] }
        petLabel = { [weak collection] pet in collection?.label(for: pet) ?? pet.id }
        restingItems = { [weak collection] in collection?.recallNodes() ?? [] }
        restingPet = { [weak collection] keeperID in collection?.restingPet(keeperID) }
    }
}
