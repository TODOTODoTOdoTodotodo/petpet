import Foundation

/// This object is responsible for the parts of the status menu only the platform shell knows or does:
/// the Claude usage summary, whether calendar access was refused, applying settings that live in the shell
/// (opacity, call detection, schedules, usage), and platform actions (open log, quit, privacy settings).
protocol AppMenuHost: AnyObject {
    /// nil이면 사용량 정보 없음, ""이면 모두 초기화됨
    var usageSummary: String? { get }
    /// 일정 권한을 거절당했는지 (권한 허용 항목을 보일지)
    var calendarAccessDenied: Bool { get }
    /// AI 작업이 끝난 앱의 Dock 아이콘을 찾을 수 있는지 (맥만)
    var supportsDockVisits: Bool { get }
    /// 일정 말풍선이 있는지 (맥만). 없으면 일정 알림 때 몬스터 항목을 숨김
    var supportsSchedules: Bool { get }
    /// 앱 아이콘이 메뉴 막대가 아니라 트레이에 있는지 (윈도우)
    var livesInTray: Bool { get }
    /// 껍데기 쪽에 적용할 설정이 바뀜 (값은 settings에서 읽음)
    func settingChanged(_ command: MenuCommand)
    func run(_ action: PlatformAction)
}

extension AppMenuHost {
    var supportsDockVisits: Bool { false }
    var supportsSchedules: Bool { false }
    var livesInTray: Bool { false }
}

/// This object is responsible for the status menu (macOS menu bar 👾, Windows tray) as data: pets, collection,
/// toggles, size, opacity, schedules, log, update check, language and quit, in one fixed order, and for carrying out a chosen
/// command — saving the setting, applying it to the pets, passing pet and collection choices to their owners,
/// and telling the shell what only it can apply.
final class AppMenu {
    private let settings: PetSettings
    private let roster: PetRoster
    private let lineup: () -> [MenuNode]
    private let collection: () -> MenuNode
    private let village: (() -> MenuNode)?
    private let load: LoadMonitor?
    private let handlers: [MenuCommandHandler]
    private weak var host: AppMenuHost?
    /// 메뉴를 다시 그려야 할 때
    var onChange: (() -> Void)?

    /// lineup·collection·village: 메뉴에 넣을 펫 구성, 도감, 마을 항목. handlers: 그 명령을 처리하는 쪽
    init(settings: PetSettings, roster: PetRoster, host: AppMenuHost,
         lineup: @escaping () -> [MenuNode], collection: @escaping () -> MenuNode, village: (() -> MenuNode)? = nil,
         load: LoadMonitor? = nil,
         handlers: [MenuCommandHandler]) {
        self.settings = settings
        self.roster = roster
        self.host = host
        self.lineup = lineup
        self.collection = collection
        self.village = village
        self.load = load
        self.handlers = handlers
    }

    /// 설정을 펫들에게 적용 (시작할 때 한 번)
    func applySettingsToPets() {
        roster.skills.isEnabled = settings.skillJumpsEnabled
        roster.chase = ChaseModes.make(settings.chaseMode)
        roster.follow.isEnabled = settings.followsActiveDisplay
        roster.rhythm.isEnabled = settings.workRhythmEnabled
        roster.typing.isEnabled = settings.typingReactionsEnabled
        roster.pranks.isEnabled = settings.cursorPranksEnabled
        roster.agents.isEnabled = settings.agentSignalsEnabled
        roster.notices.isEnabled = settings.tossesOldNotices
        roster.raid.acceptsClicks = settings.monsterClicksEnabled
        roster.raid.summonsOnSchedules = settings.monsterOnSchedules
        roster.aim.accuracy = settings.throwAccuracy
        load?.runs = settings.runsInMenuBar
        load?.showsNumbers = settings.showsLoadNumbers
    }

    func nodes() -> [MenuNode] {
        let language = settings.menuLanguage
        func text(_ key: MenuText) -> String { key.text(in: language) }
        var nodes: [MenuNode] = [.heading("🐾 DeskPet")] + loadRows() + [.separator]
        nodes += lineup()
        nodes.append(collection())
        if let village { nodes.append(village()) }
        nodes += [.heading(text(.rightClickHint)), .separator]
        nodes.append(.submenu(text(.chase), [
            .command(text(.chaseActiveWindow), .chase(ActiveWindowChase.key), checked: settings.chaseMode == ActiveWindowChase.key),
            .command(text(.chasePointer), .chase(PointerChase.key), checked: settings.chaseMode == PointerChase.key),
            .command(text(.chaseNothing), .chase(FreeRoamChase.key), checked: settings.chaseMode == FreeRoamChase.key),
        ]))
        nodes += [
            .command(text(.skillJumps), .toggle(.skillJumps), checked: settings.skillJumpsEnabled),
            .command(text(.followDisplay), .toggle(.followDisplay), checked: settings.followsActiveDisplay),
            .command(text(.quietDuringCalls), .toggle(.quietDuringCalls), checked: settings.quietDuringCalls),
            .command(MenuText.tireWithUsage(usageText(in: language), in: language), .toggle(.tiresWithUsage),
                     checked: settings.tiresWithClaudeUsage),
            .command(text(.agentSignals), .toggle(.agentSignals), checked: settings.agentSignalsEnabled),
        ]
        if host?.supportsDockVisits == true && settings.agentSignalsEnabled {
            nodes.append(.command(text(.dockVisits), .toggle(.dockVisits), checked: settings.visitsDockIcons))
        }
        nodes += [
            .command(text(.reactToTyping), .toggle(.typing), checked: settings.typingReactionsEnabled),
            .command(text(.pointerPranks), .toggle(.pointerPranks), checked: settings.cursorPranksEnabled),
            .submenu(text(.throwAccuracy), ThrowAccuracy.allCases.map { level in
                .command(MenuText.accuracy(level, in: language), .throwAccuracy(level), checked: level == settings.throwAccuracy)
            }),
            .command(text(.breakReminders), .toggle(.workRhythm), checked: settings.workRhythmEnabled),
        ]
        if load != nil { nodes.append(.submenu(text(.computerStatus), statusItems(text))) }
        nodes += [
            .submenu(text(.raid), raidItems(text)),
            .separator,
            .submenu(text(.petSize), PetSettings.scales.map { scale in
                .command(String(format: "%.1fx", Double(scale)), .scale(scale), checked: scale == settings.scale)
            }),
            .submenu(text(.opacity), PetSettings.opacities.map { alpha in
                .command("\(Int(alpha * 100))%", .opacity(alpha), checked: alpha == settings.opacity)
            }),
            .separator,
            .command(text(.scheduleBubbles), .toggle(.schedules), checked: settings.schedulesEnabled),
            .command(text(.hideScheduleTitles), .toggle(.scheduleTitles), checked: settings.hidesScheduleTitles),
            .command(text(.tossNotices), .toggle(.tossNotices), checked: settings.tossesOldNotices),
        ]
        if settings.schedulesEnabled && host?.calendarAccessDenied == true {
            nodes.append(.command(text(.allowCalendarAccess), .platform(.allowCalendarAccess)))
        }
        nodes += [
            .separator,
            .command(text(.openDebugLog), .platform(.openLog), key: "l"),
            .command(text(.checkForUpdates), .checkForUpdates),
            .command(text(.updateCheck), .toggle(.updateCheck), checked: settings.checksUpdatesAtLaunch),
            .separator,
            .submenu(text(.language), MenuLanguage.allCases.map { option in
                .command(option.displayName, .language(option), checked: option == language)
            }),
            .separator,
            .command(text(.quit), .platform(.quit), key: "q"),
        ]
        return nodes
    }

    /// 사용량 요약을 메뉴 언어로
    private func usageText(in language: MenuLanguage) -> String {
        guard let summary = host?.usageSummary else { return MenuText.usageNone.text(in: language) }
        return summary.isEmpty ? MenuText.usageReset.text(in: language) : summary
    }

    // MARK: - Commands

    /// 메뉴(메뉴바·펫 우클릭)에서 고른 일
    func perform(_ command: MenuCommand) {
        if handlers.contains(where: { $0.perform(command) }) { return }
        switch command {
        case .chase(let key):
            guard key != settings.chaseMode else { return }
            settings.chaseMode = key
            roster.chase = ChaseModes.make(key)
        case .scale(let scale):
            settings.scale = scale
            roster.rescale(scale)
        case .opacity(let alpha):
            settings.opacity = alpha
            host?.settingChanged(command)
        case .throwAccuracy(let level):
            settings.throwAccuracy = level
            roster.aim.accuracy = level
        case .language(let language):
            settings.menuLanguage = language
        case .toggle(let toggle):
            flip(toggle)
            host?.settingChanged(command)
        case .summonMonster:
            roster.raid.summon()
            return
        case .platform(let action):
            host?.run(action)
            return
        default:
            return
        }
        onChange?()
    }

    /// 머리줄 아래 CPU와 메모리 줄 (수치 보기를 켰을 때만)
    func loadRows() -> [MenuNode] {
        guard let numbers = load?.numbers else { return [] }
        var cpu = MenuNode.info(numbers.cpuLine())
        cpu.live = .cpu
        var memory = MenuNode.info(numbers.memoryLine(in: settings.menuLanguage))
        memory.live = .memory
        return [cpu, memory]
    }

    /// 컴퓨터 상태 하위 메뉴: 달리기, 수치 보기
    private func statusItems(_ text: (MenuText) -> String) -> [MenuNode] {
        let run: MenuText = host?.livesInTray == true ? .runInTray : .runInMenuBar
        return [
            .command(text(run), .toggle(.menuBarRunner), checked: settings.runsInMenuBar),
            .command(text(.showLoadNumbers), .toggle(.loadNumbers), checked: settings.showsLoadNumbers),
        ]
    }

    /// 레이드 하위 메뉴: 소환, 클릭으로 거들기, (일정 말풍선이 있으면) 일정 알림 때 몬스터
    private func raidItems(_ text: (MenuText) -> String) -> [MenuNode] {
        var items: [MenuNode] = [
            .command(text(.summonMonster), .summonMonster),
            .command(text(.monsterClicks), .toggle(.monsterClicks), checked: settings.monsterClicksEnabled),
        ]
        if host?.supportsSchedules == true {
            items.append(.command(text(.monsterOnSchedules), .toggle(.monsterOnSchedules), checked: settings.monsterOnSchedules))
        }
        return items
    }

    private func flip(_ toggle: MenuToggle) {
        switch toggle {
        case .skillJumps:
            settings.skillJumpsEnabled.toggle()
            roster.skills.isEnabled = settings.skillJumpsEnabled
        case .followDisplay:
            settings.followsActiveDisplay.toggle()
            roster.follow.isEnabled = settings.followsActiveDisplay
        case .typing:
            settings.typingReactionsEnabled.toggle()
            roster.typing.isEnabled = settings.typingReactionsEnabled
        case .pointerPranks:
            settings.cursorPranksEnabled.toggle()
            roster.pranks.isEnabled = settings.cursorPranksEnabled
        case .workRhythm:
            settings.workRhythmEnabled.toggle()
            roster.rhythm.isEnabled = settings.workRhythmEnabled
        case .menuBarRunner:
            settings.runsInMenuBar.toggle()
            load?.runs = settings.runsInMenuBar
        case .loadNumbers:
            settings.showsLoadNumbers.toggle()
            load?.showsNumbers = settings.showsLoadNumbers
        case .quietDuringCalls:
            settings.quietDuringCalls.toggle()
        case .tiresWithUsage:
            settings.tiresWithClaudeUsage.toggle()
        case .agentSignals:
            settings.agentSignalsEnabled.toggle()
            roster.agents.isEnabled = settings.agentSignalsEnabled
        case .dockVisits:
            settings.visitsDockIcons.toggle()
        case .tossNotices:
            settings.tossesOldNotices.toggle()
            roster.notices.isEnabled = settings.tossesOldNotices
        case .monsterClicks:
            settings.monsterClicksEnabled.toggle()
            roster.raid.acceptsClicks = settings.monsterClicksEnabled
        case .monsterOnSchedules:
            settings.monsterOnSchedules.toggle()
            roster.raid.summonsOnSchedules = settings.monsterOnSchedules
        case .schedules:
            settings.schedulesEnabled.toggle()
        case .scheduleTitles:
            settings.hidesScheduleTitles.toggle()
        case .updateCheck:
            settings.checksUpdatesAtLaunch.toggle()
        }
    }
}
