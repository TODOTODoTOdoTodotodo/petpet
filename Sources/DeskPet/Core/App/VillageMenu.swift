import Foundation

/// This object is responsible for keeping the village between launches through the same kind of archive the collection
/// uses: loading it, moving an unreadable copy aside instead of deleting it (and starting with a campfire), and saving.
final class VillageStore {
    private let archive: TreasuryArchive
    var onEvent: ((String) -> Void)?

    init(archive: TreasuryArchive) {
        self.archive = archive
    }

    func load(now: Date = Date()) -> VillageLedger {
        let data = archive.loadData()
        let (ledger, broken) = VillageLedger.restore(from: data, now: now)
        if broken, let data {
            archive.setAside(data)
            onEvent?("⚠️ village data unreadable, moved aside, starting with a campfire")
        }
        return ledger
    }

    func save(_ ledger: VillageLedger) {
        archive.save(ledger.encoded())
    }
}

/// This object is responsible for the Village submenu as data (the next building and progress, how each resource is
/// earned and what it earned today, handing over spare finds, hiding the village, moving it to the right corner and the pets' village chatter) and for carrying out
/// those choices: saving the setting, applying it to the village, and recording a handed-over find as decor.
final class VillageMenu: MenuCommandHandler {
    private let guide: VillageGuide
    private let treasury: Treasury
    private let store: VillageStore
    private let settings: PetSettings
    var onChange: (() -> Void)?
    var onEvent: ((String) -> Void)?

    init(guide: VillageGuide, treasury: Treasury, store: VillageStore, settings: PetSettings) {
        self.guide = guide
        self.treasury = treasury
        self.store = store
        self.settings = settings
    }

    /// 설정을 마을에 적용 (시작할 때 한 번)
    func apply() {
        guide.isHidden = settings.villageHidden
        guide.onRight = settings.villageOnRight
        guide.chatters = settings.villageChatter
        guide.language = { [settings] in settings.menuLanguage }
    }

    func menuNode() -> MenuNode {
        let language = settings.menuLanguage
        let ledger = guide.ledger
        let day = Treasury.day(of: guide.now())
        var nodes: [MenuNode] = [
            .heading(VillageText.progress(ledger.nextBuilding, ledger: ledger, in: language)),
            .info(VillageText.builtList(ledger.buildings, in: language)),
            .separator,
        ]
        nodes += VillageResource.allCases.map { resource in
            .info(VillageText.resourceLine(resource, how: guide.howToEarn(resource, in: language), ledger: ledger, day: day,
                                           in: language))
        }
        nodes += [
            .separator,
            .submenu(VillageText.depositMenu(in: language), depositItems(ledger: ledger, day: day, in: language)),
            .separator,
            .command(VillageText.hide(in: language), .village(.toggleHidden), checked: settings.villageHidden),
            .command(VillageText.rightCorner(in: language), .village(.toggleRight), checked: settings.villageOnRight),
            .command(VillageText.chatter(in: language), .village(.toggleChatter), checked: settings.villageChatter),
        ]
        return .submenu(VillageText.menuTitle(in: language), nodes)
    }

    /// 남는 물건이 있는 것만. 오늘 장식 몫이 찼으면 누를 수 없음
    private func depositItems(ledger: VillageLedger, day: String, in language: MenuLanguage) -> [MenuNode] {
        let spares = ItemCatalog.all.compactMap { item -> (ItemKind, Int)? in
            let spare = ledger.spare(of: item.id, found: treasury.count(of: item))
            return spare > 0 ? (item, spare) : nil
        }
        guard !spares.isEmpty else { return [.info(VillageText.depositNone(in: language))] }
        let open = ledger.canEarnMore(.decor, on: day)
        var nodes: [MenuNode] = open ? [] : [.info(VillageText.depositFull(in: language)), .separator]
        nodes += spares.map { item, spare in
            .command(VillageText.depositLine(item, spare: spare, in: language), .village(.deposit(itemID: item.id)), enabled: open,
                     icon: MenuIcon(name: item.id, rows: item.rows, palette: item.palette))
        }
        return nodes
    }

    func perform(_ command: MenuCommand) -> Bool {
        guard case .village(let choice) = command else { return false }
        switch choice {
        case .deposit(let itemID):
            guard let item = ItemCatalog.all.first(where: { $0.id == itemID }),
                  guide.ledger.deposit(itemID, found: treasury.count(of: item), on: Treasury.day(of: guide.now())) else { return true }
            guide.record(.deposited(1))
            onEvent?("🏘️ handed over \(itemID)")
        case .toggleHidden:
            settings.villageHidden.toggle()
            guide.isHidden = settings.villageHidden
        case .toggleRight:
            settings.villageOnRight.toggle()
            guide.onRight = settings.villageOnRight
        case .toggleChatter:
            settings.villageChatter.toggle()
            guide.chatters = settings.villageChatter
        }
        store.save(guide.ledger)
        onChange?()
        return true
    }
}
