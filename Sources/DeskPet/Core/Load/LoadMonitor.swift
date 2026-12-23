import Foundation

/// This object is responsible for drawing what `LoadMonitor` decides, on the macOS menu bar button or the Windows tray icon.
protocol LoadDisplay: AnyObject {
    /// 달리는 펫의 그림이 바뀜. nil이면 평소 아이콘으로 되돌림
    func show(_ pose: RunnerPose?, of look: PetAppearance?)
    /// 수치가 바뀜. nil이면 수치를 지움
    func show(_ numbers: LoadNumbers?)
}

/// This object is responsible for the computer-status extras of the menu bar or tray: it reads the load only while
/// something needs it, runs the first pet at a matching pace, and tells the display only when a picture or number changes.
final class LoadMonitor {
    /// 메뉴 막대나 트레이에서 펫이 달림
    var runs = false { didSet { if runs != oldValue { switched() } } }
    /// CPU와 메모리 수치를 보임
    var showsNumbers = false {
        didSet {
            guard showsNumbers != oldValue else { return }
            meter.readSoon()
            switched()
        }
    }
    weak var display: LoadDisplay?
    /// 달릴 펫의 모습 (첫 번째 펫)
    var look: () -> PetAppearance? = { nil }
    /// 마지막 입력 뒤 지난 시간
    var idleSeconds: () -> TimeInterval = { 0 }
    /// 시스템의 동작 줄이기 설정
    var reducesMotion: () -> Bool = { false }

    private let meter: LoadMeter
    /// 그림을 고르는 간격
    private let frameInterval: TimeInterval
    private var runner = IconRunner()
    private var lastFrame: TimeInterval?
    private var shownPose: RunnerPose?
    private weak var shownLook: PetAppearance?
    private var shownNumbers: LoadNumbers?

    init(source: LoadSource, framesPerSecond: Double) {
        meter = LoadMeter(source: source)
        frameInterval = 1 / framesPerSecond
    }

    /// 메뉴에 쓸 지금 수치. 수치 보기가 꺼져 있으면 nil
    var numbers: LoadNumbers? {
        showsNumbers ? LoadNumbers(cpu: meter.cpu, memory: meter.memory) : nil
    }

    /// 앱의 틱마다 부름
    func tick(now: TimeInterval) {
        guard runs || showsNumbers else { return }
        meter.step(now: now, readsMemory: showsNumbers)
        refreshNumbers()
        guard runs else { return }
        // 60Hz 틱이 조금 일찍 와도 한 박자 밀리지 않게 여유를 둠
        if let lastFrame, now - lastFrame < frameInterval - 0.004 { return }
        let dt = min(max(now - (lastFrame ?? now), 0), 0.5)
        lastFrame = now
        guard let look = look() else { return clearRunner() }
        let away = idleSeconds() >= BehaviorPlanner.sleepAfterIdleSeconds
        let pose = runner.advance(dt, load: meter.cpu ?? 0, isAway: away, holdsStill: reducesMotion()) {
            look.frameCount(of: $0, facing: .east)
        }
        guard pose != shownPose || look !== shownLook else { return }
        shownPose = pose
        shownLook = look
        display?.show(pose, of: look)
    }

    private func switched() {
        if !runs {
            clearRunner()
            lastFrame = nil
        }
        if !runs && !showsNumbers { meter.reset() }
        refreshNumbers()
    }

    private func clearRunner() {
        guard shownPose != nil else { return }
        shownPose = nil
        shownLook = nil
        display?.show(nil, of: nil)
    }

    private func refreshNumbers() {
        let now = numbers
        guard now != shownNumbers else { return }
        shownNumbers = now
        display?.show(now)
    }
}
