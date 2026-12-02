import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// This object is responsible for one published DeskPet release as read from GitHub's "latest release" answer:
/// its version, and the release page built from that version (the address in the answer itself is not trusted).
struct ReleaseNote: Equatable {
    /// 공개 저장소 (릴리스 페이지와 API 주소)
    static let repository = "TODOTODoTOdoTodotodo/petpet"

    let version: String

    var page: URL {
        URL(string: "https://github.com/\(Self.repository)/releases/tag/v\(version)")!
    }

    /// {"tag_name": "v1.4", "draft": false, "prerelease": false, …}. 초안·미리보기 판이나 읽을 수 없는 태그면 nil
    static func latest(from data: Data) -> ReleaseNote? {
        guard data.count <= 512 * 1024,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String, let version = AppVersion.normalized(tag),
              json["draft"] as? Bool != true, json["prerelease"] as? Bool != true else { return nil }
        return ReleaseNote(version: version)
    }
}

/// This object is responsible for fetching the raw answer about the latest published release. It may answer on
/// any thread, and with nil when the network or the server fails.
protocol ReleaseFeed: AnyObject {
    func fetchLatest(_ done: @escaping (Data?) -> Void)
}

/// This object is responsible for asking GitHub's public API for DeskPet's latest release: one anonymous GET with
/// a plain client name, no account, token or anything about the user or the machine.
final class GitHubReleaseFeed: ReleaseFeed {
    static let address = URL(string: "https://api.github.com/repos/\(ReleaseNote.repository)/releases/latest")!
    /// 응답을 기다리는 최대 시간
    static let timeout: TimeInterval = 10

    func fetchLatest(_ done: @escaping (Data?) -> Void) {
        var request = URLRequest(url: Self.address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: Self.timeout)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("DeskPet", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            done(ok ? data : nil)
        }.resume()
    }
}

/// 업데이트 확인 결과
enum UpdateStatus: Equatable {
    case newer(ReleaseNote)
    case upToDate
    case failed

    init(current: String, latest: ReleaseNote?) {
        guard let latest else { self = .failed; return }
        self = AppVersion.isNewer(latest.version, than: current) ? .newer(latest) : .upToDate
    }
}

/// This object is responsible for telling the user about new DeskPet releases: checking the latest published
/// release once at launch (when allowed) or when "Check for Updates" is chosen, and showing the result the same
/// way both times — a new version with a button to its download page — while a launch check stays silent when
/// already up to date or offline. The answer may arrive on any thread; the shell calls `poll()` on the main thread
/// (each frame tick, or after `onReady`) and only then are dialogs shown.
final class UpdateCenter: MenuCommandHandler {
    let current: String
    /// 결과가 준비됨 (아무 스레드에서 부름). 껍데기는 메인 스레드에서 poll()을 부름
    var onReady: (() -> Void)?
    var onEvent: ((String) -> Void)?

    private let feed: ReleaseFeed
    private let dialogs: MenuDialogs
    private let language: () -> MenuLanguage
    private let openPage: (URL) -> Void
    private let lock = NSLock()
    private var inFlight = false
    /// 확인 중에 메뉴로 다시 물으면 결과를 사용자에게 꼭 보여 줌
    private var wantsAnswer = false
    private var pending: UpdateStatus?

    init(current: String = AppVersion.current, feed: ReleaseFeed, dialogs: MenuDialogs,
         language: @escaping () -> MenuLanguage, openPage: @escaping (URL) -> Void) {
        self.current = current
        self.feed = feed
        self.dialogs = dialogs
        self.language = language
        self.openPage = openPage
    }

    /// 실행 시 확인 (설정에서 켰을 때만)
    func checkAtLaunch(enabled: Bool) {
        guard enabled else { return }
        check(manual: false)
    }

    func perform(_ command: MenuCommand) -> Bool {
        guard command == .checkForUpdates else { return false }
        check(manual: true)
        return true
    }

    /// 받아 둔 결과가 있으면 알림 (메인 스레드)
    func poll() {
        lock.lock()
        let status = pending
        let manual = wantsAnswer
        if status != nil { (pending, wantsAnswer) = (nil, false) }
        lock.unlock()
        guard let status else { return }
        present(status, manual: manual)
    }

    private func check(manual: Bool) {
        lock.lock()
        wantsAnswer = wantsAnswer || manual
        let started = inFlight
        inFlight = true
        lock.unlock()
        guard !started else { return }
        onEvent?("🆕 checking for updates (\(manual ? "menu" : "launch"))")
        feed.fetchLatest { [weak self] data in
            guard let self else { return }
            let status = UpdateStatus(current: self.current, latest: data.flatMap(ReleaseNote.latest(from:)))
            self.lock.lock()
            self.pending = status
            self.inFlight = false
            self.lock.unlock()
            self.onReady?()
        }
    }

    private func present(_ status: UpdateStatus, manual: Bool) {
        let language = language()
        switch status {
        case .newer(let note):
            onEvent?("🆕 new version \(note.version) (now \(current))")
            let title = MenuText.newVersionTitle(note.version, in: language)
            let message = MenuText.newVersionMessage(current: current, latest: note.version, in: language)
            if dialogs.confirm(title: title, message: message,
                               confirm: MenuText.download.text(in: language), cancel: MenuText.later.text(in: language)) {
                openPage(note.page)
            }
        case .upToDate:
            onEvent?("🆕 up to date (\(current))")
            guard manual else { return }
            dialogs.inform(title: MenuText.upToDate.text(in: language), message: "DeskPet \(current)",
                           ok: MenuText.ok.text(in: language))
        case .failed:
            onEvent?("🆕 update check failed")
            guard manual else { return }
            dialogs.inform(title: MenuText.updateFailed.text(in: language), message: MenuText.updateFailedMessage.text(in: language),
                           ok: MenuText.ok.text(in: language))
        }
    }
}
