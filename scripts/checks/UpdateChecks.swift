import Foundation

/// This object is responsible for checking the update notice: version ordering, reading GitHub's latest release
/// answer, and what the user sees at launch and from the menu (new version, up to date, offline) with a fake feed.
enum UpdateChecks {
    static func run(_ check: Checker) {
        check.section("업데이트 확인")
        check.expect(AppVersion.isNewer("1.4", than: "1.3"), "1.4가 1.3보다 새 판")
        check.expect(AppVersion.isNewer("v1.10", than: "1.9"), "1.10이 1.9보다 새 판 (숫자로 비교)")
        check.expect(AppVersion.isNewer("1.3.1", than: "1.3"), "1.3.1이 1.3보다 새 판")
        check.expect(!AppVersion.isNewer("1.3", than: "1.3.0") && !AppVersion.isNewer("1.3.0", than: "1.3"), "1.3과 1.3.0은 같은 판")
        check.expect(!AppVersion.isNewer("1.2", than: "1.3"), "옛 판은 새 판이 아님")
        check.expect(!AppVersion.isNewer("1.4-beta", than: "1.3") && !AppVersion.isNewer("", than: "1.3"), "읽을 수 없는 판 번호는 새 판이 아님")
        check.expect(AppVersion.normalized(AppVersion.current) == AppVersion.current, "지금 판 번호를 읽을 수 있음", AppVersion.current)

        let answer = #"{"tag_name": "v1.4", "html_url": "https://example.com/elsewhere", "draft": false, "prerelease": false}"#
        let note = ReleaseNote.latest(from: Data(answer.utf8))
        check.expect(note?.version == "1.4", "태그에서 판 번호를 읽음 (v 뗌)", "\(String(describing: note))")
        check.expect(note?.page.absoluteString == "https://github.com/TODOTODoTOdoTodotodo/petpet/releases/tag/v1.4",
                     "내려받기 페이지는 응답 주소가 아니라 저장소 릴리스 주소", note?.page.absoluteString ?? "")
        check.expect(ReleaseNote.latest(from: Data(#"{"tag_name": "v1.5", "prerelease": true}"#.utf8)) == nil, "미리보기 판은 알리지 않음")
        check.expect(ReleaseNote.latest(from: Data(#"{"message": "Not Found"}"#.utf8)) == nil, "태그가 없는 응답은 무시")
        check.expect(ReleaseNote.latest(from: Data("<html>".utf8)) == nil, "JSON이 아닌 응답은 무시")

        let (feed, dialogs, opened, center) = make(current: "1.3")
        feed.answer = Data(#"{"tag_name": "v1.4"}"#.utf8)
        center.checkAtLaunch(enabled: false)
        check.expect(feed.requests == 0, "실행 시 확인을 끄면 묻지 않음")

        center.checkAtLaunch(enabled: true)
        check.expect(feed.requests == 1 && dialogs.confirms == 0, "결과는 poll 전에는 보이지 않음 (메인 스레드에서만 알림)")
        center.poll()
        check.expect(dialogs.confirms == 1 && dialogs.lastConfirm?.title == "DeskPet 1.4 is out", "실행 시 새 판 알림",
                     dialogs.lastConfirm?.title ?? "")
        check.expect(dialogs.lastConfirm?.message.contains("1.3") == true && dialogs.lastConfirm?.message.contains("1.4") == true,
                     "알림에 지금 판과 새 판", dialogs.lastConfirm?.message ?? "")
        check.expect(opened.urls.map(\.absoluteString) == ["https://github.com/TODOTODoTOdoTodotodo/petpet/releases/tag/v1.4"],
                     "내려받기를 누르면 릴리스 페이지를 엶")
        center.poll()
        check.expect(dialogs.confirms == 1, "한 번 보인 결과는 다시 보이지 않음")

        dialogs.answer = false
        check.expect(center.perform(.checkForUpdates), "메뉴의 업데이트 확인을 처리함")
        center.poll()
        check.expect(dialogs.confirms == 2 && opened.urls.count == 1, "메뉴로 확인해도 같은 새 판 알림, 나중에를 누르면 페이지를 열지 않음")
        check.expect(!center.perform(.summonMonster), "다른 명령은 넘김")

        let (latestFeed, latestDialogs, _, latest) = make(current: "1.4")
        latestFeed.answer = Data(#"{"tag_name": "v1.4"}"#.utf8)
        latest.checkAtLaunch(enabled: true)
        latest.poll()
        check.expect(latestDialogs.confirms == 0 && latestDialogs.notices.isEmpty, "실행 시 이미 최신이면 조용히")
        _ = latest.perform(.checkForUpdates)
        latest.poll()
        check.expect(latestDialogs.notices.first?.title == "You're up to date!" && latestDialogs.notices.first?.message == "DeskPet 1.4",
                     "메뉴로 확인하면 최신 버전 알림과 지금 판 번호", "\(latestDialogs.notices)")

        let (offlineFeed, offlineDialogs, _, offline) = make(current: "1.3")
        offlineFeed.answer = nil
        offline.checkAtLaunch(enabled: true)
        offline.poll()
        check.expect(offlineDialogs.notices.isEmpty, "실행 시 연결 실패는 조용히")
        _ = offline.perform(.checkForUpdates)
        offline.poll()
        check.expect(offlineDialogs.notices.first?.title == "Couldn't check for updates", "메뉴로 확인하다 실패하면 알림")

        let (slowFeed, slowDialogs, _, slow) = make(current: "1.4")
        slowFeed.holds = true
        slowFeed.answer = Data(#"{"tag_name": "v1.4"}"#.utf8)
        slow.checkAtLaunch(enabled: true)
        _ = slow.perform(.checkForUpdates)
        check.expect(slowFeed.requests == 1, "확인 중에 다시 물으면 한 번만 요청")
        slowFeed.release()
        slow.poll()
        check.expect(slowDialogs.notices.count == 1, "실행 시 확인 중에 메뉴로 물으면 최신이어도 알림")

        check.section("업데이트 메뉴")
        let settings = PetSettings(store: JSONFileSettingsStore(fileURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("deskpet-update-\(UUID().uuidString).json")))
        settings.menuLanguage = .korean
        check.expect(settings.checksUpdatesAtLaunch, "실행 시 업데이트 확인은 기본 켜짐")
        let menu = AppMenu(settings: settings, roster: PetRoster(), host: ScriptedMenuHost(),
                           lineup: { [] }, collection: { .heading("") }, handlers: [center])
        let nodes = menu.nodes()
        check.expect(nodes.find("업데이트 확인…")?.kind == .command(.checkForUpdates), "메뉴에 업데이트 확인")
        check.expect(nodes.find("실행 시 업데이트 확인")?.checked == true, "메뉴에 실행 시 확인 (켜짐 표시)")
        let before = dialogs.confirms
        menu.perform(.checkForUpdates)
        center.poll()
        check.expect(dialogs.confirms == before + 1, "메뉴 명령이 업데이트 확인으로 이어짐")
        menu.perform(.toggle(.updateCheck))
        check.expect(!settings.checksUpdatesAtLaunch && menu.nodes().find("실행 시 업데이트 확인")?.checked == false, "실행 시 확인 끄기 저장")
    }

    private static func make(current: String) -> (ScriptedReleaseFeed, ScriptedDialogs, OpenedPages, UpdateCenter) {
        let feed = ScriptedReleaseFeed()
        let dialogs = ScriptedDialogs()
        let opened = OpenedPages()
        let center = UpdateCenter(current: current, feed: feed, dialogs: dialogs, language: { .english }) { opened.urls.append($0) }
        return (feed, dialogs, opened, center)
    }
}

/// This object is responsible for answering release questions in checks, right away or when released.
final class ScriptedReleaseFeed: ReleaseFeed {
    var answer: Data?
    /// true면 release()를 부를 때까지 답하지 않음
    var holds = false
    private(set) var requests = 0
    private var waiting: [(Data?) -> Void] = []

    func fetchLatest(_ done: @escaping (Data?) -> Void) {
        requests += 1
        if holds { waiting.append(done) } else { done(answer) }
    }

    func release() {
        let callbacks = waiting
        waiting = []
        callbacks.forEach { $0(answer) }
    }
}

/// This object is responsible for remembering which pages a check asked to open.
final class OpenedPages {
    var urls: [URL] = []
}
