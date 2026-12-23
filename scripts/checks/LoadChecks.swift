import Foundation

/// This object is responsible for checking the computer-status extras: CPU ticks to a steady load, memory and number
/// texts, the runner's pace and poses, one shared crop for every frame, and the monitor reading only when something is on
/// and redrawing only on change.
enum LoadChecks {
    static func run(_ check: Checker, skinsDirectory: URL) {
        meter(check)
        numbers(check)
        runner(check)
        crop(check, skinsDirectory: skinsDirectory)
        monitor(check)
        menu(check)
    }

    // MARK: - Reading

    private static func meter(_ check: Checker) {
        check.section("컴퓨터 상태: CPU와 메모리 읽기")
        let before = CPUTicks(used: [100, 50], idle: 850)
        check.expect(CPUTicks(used: [130, 60], idle: 910).share(since: before) == 0.4, "틱 차이로 비율 (40 / 100)")
        check.expect(before.share(since: before) == nil, "지난 시간이 없으면 모름")
        let wrapped = CPUTicks(used: [UInt32.max - 9, 0], idle: UInt32.max - 29)
        check.expect(CPUTicks(used: [10, 0], idle: 30).share(since: wrapped) == 0.25, "32비트를 넘쳐 0으로 돌아가도 맞음",
                     "\(String(describing: CPUTicks(used: [10, 0], idle: 30).share(since: wrapped)))")
        check.expect(CPUTicks(used: [150, 50], idle: 845).share(since: before) == 1, "조금 되돌아간 값은 0으로 봄")

        let source = ScriptedLoad()
        let meter = LoadMeter(source: source)
        meter.step(now: 0, readsMemory: false)
        check.expect(meter.cpu == nil && source.cpuReads == 1 && source.memoryReads == 0, "첫 값은 기준만, 메모리는 안 읽음")
        source.work(0.8)
        meter.step(now: 2.9, readsMemory: false)
        check.expect(source.cpuReads == 1, "3초 전에는 다시 읽지 않음")
        meter.step(now: 3, readsMemory: false)
        check.expect(near(meter.cpu, 0.8), "둘째 값부터 부하", "\(String(describing: meter.cpu))")
        source.work(0.4)
        meter.step(now: 6, readsMemory: true)
        check.expect(near(meter.cpu, 0.6) && meter.memory != nil, "새 값과 앞 값을 반씩 섞음", "\(String(describing: meter.cpu))")
        source.work(0)
        meter.step(now: 17, readsMemory: false)
        check.expect(near(meter.cpu, 0.6), "10초 넘게 벌어진 값은 버림")
        source.work(0)
        meter.step(now: 20, readsMemory: false)
        check.expect(near(meter.cpu, 0.3), "버린 값을 기준으로 다시 이어 감")
        source.fails = true
        meter.step(now: 23, readsMemory: true)
        check.expect(near(meter.cpu, 0.3) && meter.memory != nil, "읽지 못하면 앞 값 유지")
        meter.reset()
        check.expect(meter.cpu == nil && meter.memory == nil, "비우면 처음부터")
    }

    private static func numbers(_ check: Checker) {
        check.section("컴퓨터 상태: 수치 글")
        let gigabyte = 1_073_741_824.0
        let use = MemoryUse(used: UInt64(31.6 * gigabyte), total: UInt64(36 * gigabyte), pressure: .warning)
        let busy = LoadNumbers(cpu: 0.384, memory: use)
        check.expect(busy.cpuLine() == "CPU 38%" && busy.memoryLine(in: .korean) == "메모리 88% (31.6 / 36.0 GB), 압박 주의",
                     "메뉴 두 줄", busy.memoryLine(in: .korean))
        check.expect(busy.memoryLine(in: .english) == "Memory 88% (31.6 / 36.0 GB), pressure high", "영어", busy.memoryLine(in: .english))
        check.expect(busy.tip(in: .korean) == "DeskPet, CPU 38%, 메모리 88%", "아이콘 설명", busy.tip(in: .korean))
        let calm = LoadNumbers(cpu: 0, memory: MemoryUse(used: 0, total: UInt64(gigabyte)))
        check.expect(calm.cpuText == "0%" && calm.memoryLine(in: .korean) == "메모리 0% (0.0 / 1.0 GB)", "0%, 압박이 보통이면 안 씀")
        let full = LoadNumbers(cpu: 1.2, memory: MemoryUse(used: 9, total: 8, pressure: .critical))
        check.expect(full.cpuText == "100%" && full.memoryText == "100%" && full.memoryLine(in: .korean).hasSuffix("압박 위험"), "100%를 넘지 않음")
        let unknown = LoadNumbers(cpu: nil, memory: nil)
        check.expect(unknown.cpuLine() == "CPU --" && unknown.memoryLine(in: .korean) == "메모리 --", "모르면 --")
    }

    // MARK: - Running

    private static func runner(_ check: Checker) {
        check.section("컴퓨터 상태: 달리기")
        check.expect(IconRunner.laps(at: 0) == 0.5 && IconRunner.laps(at: 0.2) == 1 && IconRunner.laps(at: 1) == 3 && IconRunner.laps(at: 5) == 3,
                     "부하 0, 20, 100%에서 초당 0.5, 1, 3바퀴")
        for load in [0.0, 0.5, 1.0] {
            let expected = IconRunner.laps(at: load) * 10
            let short = laps(frames: 2, load: load), long = laps(frames: 16, load: load)
            check.expect(abs(short - expected) <= 1 && abs(long - expected) <= 1, "프레임이 2장이든 16장이든 같은 빠르기 (\(Int(load * 100))%)",
                         "2장 \(short), 16장 \(long), 기대 \(expected)")
        }
        var runner = IconRunner()
        let walk: (AnimationKind) -> Int = { _ in 8 }
        var pose = RunnerPose(kind: .walk, frame: 0)
        for _ in 0..<10 { pose = runner.advance(1.0 / 60, load: 0, isAway: false, holdsStill: false, frames: walk) }
        let faster = runner.advance(1.0 / 60, load: 1, isAway: false, holdsStill: false, frames: walk)
        check.expect(faster.frame - pose.frame <= 1 && faster.frame >= pose.frame, "빠르기가 바뀌어도 그림이 튀지 않음", "\(pose.frame) → \(faster.frame)")
        let nap = runner.advance(0.7, load: 1, isAway: true, holdsStill: false) { _ in 2 }
        check.expect(nap == RunnerPose(kind: .sleep, frame: 1), "자리를 비우면 잠", "\(nap)")
        check.expect(runner.advance(1, load: 1, isAway: true, holdsStill: true, frames: walk) == RunnerPose(kind: .idle, frame: 0), "동작 줄이기면 서 있음")
        check.expect(runner.advance(0.3, load: 1, isAway: false, holdsStill: false) { _ in 0 }.frame == 0, "프레임이 없어도 안전함")
    }

    /// 10초 동안 돈 바퀴 수 (첫 프레임으로 돌아온 횟수)
    private static func laps(frames: Int, load: Double) -> Double {
        var runner = IconRunner()
        var last = 0, laps = 0
        for _ in 0..<150 {
            let frame = runner.advance(1.0 / 15, load: load, isAway: false, holdsStill: false) { _ in frames }.frame
            if frame < last { laps += 1 }
            last = frame
        }
        return Double(laps)
    }

    private static func crop(_ check: Checker, skinsDirectory: URL) {
        check.section("컴퓨터 상태: 아이콘 자르기")
        let low = dot(x: 2, y: 9), high = dot(x: 5, y: 6)
        let shared = IconCrop([low, high])
        check.expect(shared?.side == 4 && shared?.originX == 2 && shared?.originY == 6, "모든 프레임을 합친 정사각형", "\(String(describing: shared))")
        check.expect(IconCrop([PremultipliedImage(width: 4, height: 4, bgra: [UInt8](repeating: 0, count: 64))]) == nil && IconCrop([]) == nil,
                     "보이는 것이 없으면 없음")
        if let shared {
            let plain = shared.cut(low, size: 4), flipped = shared.cut(low, size: 4, mirrored: true)
            check.expect(visible(plain) == [12] && visible(flipped) == [15], "발은 바닥, 좌우 반전은 정사각형 안에서", "\(visible(plain)) \(visible(flipped))")
            check.expect(visible(shared.cut(low, size: 8)) == [48, 49, 56, 57], "두 배로 늘려도 도트가 네모")
        }
        let library = SkinLibrary(directory: skinsDirectory, loader: DecodedFrame.load)
        var bad: [String] = []
        for name in library.names {
            guard let skin = library.skins[name] else { continue }
            for kind in [AnimationKind.walk, .sleep, .idle] {
                let strip = skin.strip(for: kind, facing: .east)
                let images = strip.map { PremultipliedImage(pixels: $0.texture.pixels) }
                let fits = IconCrop(images).map { crop in images.allSatisfy { !visible(crop.cut($0, size: 18)).isEmpty } } ?? false
                if strip.isEmpty || strip.count != skin.frameCount(of: kind, facing: .east) || !fits { bad.append("\(name) \(kind)") }
            }
        }
        check.expect(!library.names.isEmpty && bad.isEmpty, "모든 스킨의 걷기, 잠, 서기를 아이콘으로 만들 수 있음", bad.joined(separator: ", "))
    }

    // MARK: - Monitor and menu

    private static func monitor(_ check: Checker) {
        check.section("컴퓨터 상태: 켜고 끄기")
        let source = ScriptedLoad(), display = RecordedDisplay()
        let monitor = LoadMonitor(source: source, framesPerSecond: 15)
        let first = Walker(), second = Walker()
        var look: PetAppearance? = first
        var idle: TimeInterval = 0
        monitor.display = display
        monitor.look = { look }
        monitor.idleSeconds = { idle }
        var now = 0.0
        func run(_ seconds: Double) {
            for _ in 0..<Int(seconds * 60) {
                now += 1.0 / 60
                source.work(0.5, for: 1.0 / 60)
                monitor.tick(now: now)
            }
        }
        run(10)
        check.expect(source.cpuReads == 0 && source.memoryReads == 0 && display.poses.isEmpty, "둘 다 꺼져 있으면 읽지도 그리지도 않음")
        monitor.runs = true
        run(9)
        check.expect(source.cpuReads == 3 && source.memoryReads == 0 && monitor.numbers == nil, "달리기만 켜면 메모리는 읽지 않음",
                     "CPU \(source.cpuReads) 메모리 \(source.memoryReads)")
        let perSecond = Double(display.poses.count) / 9
        check.expect(perSecond > 8 && perSecond <= 15 && zip(display.poses, display.poses.dropFirst()).allSatisfy { $0 != $1 },
                     "그림이 바뀔 때만, 초당 15번 안", "\(perSecond)")
        let drawn = display.poses.count
        look = second
        run(0.1)
        check.expect(display.poses.count > drawn && (display.looks.last ?? nil) === second, "첫 번째 펫이 바뀌면 따라 바뀜")
        idle = BehaviorPlanner.sleepAfterIdleSeconds
        run(1)
        check.expect(display.poses.last??.kind == .sleep, "3분 입력이 없으면 잠")
        look = nil
        run(0.2)
        check.expect(display.poses.last == .some(nil), "펫이 없으면 평소 아이콘")
        look = first
        idle = 0
        monitor.showsNumbers = true
        check.expect(display.numbers.last??.memoryText == "--", "켠 순간에는 -- 로 자리를 잡음")
        run(0.1)
        check.expect(source.memoryReads == 1 && display.numbers.last??.memoryText == "50%", "켜자마자 메모리를 읽음",
                     "\(source.memoryReads) \(display.numbers.last??.memoryText ?? "")")
        let told = display.numbers.count
        run(12)
        check.expect(display.numbers.count == told && monitor.numbers?.cpu == 50, "숫자가 같으면 다시 그리지 않음",
                     "\(told) → \(display.numbers.count), CPU \(monitor.numbers?.cpu ?? -1)")
        monitor.runs = false
        monitor.showsNumbers = false
        check.expect(display.poses.last == .some(nil) && display.numbers.last == .some(nil), "끄면 바로 평소 아이콘")
        let reads = source.cpuReads
        run(10)
        check.expect(source.cpuReads == reads, "끄면 읽기도 멈춤")
    }

    private static func menu(_ check: Checker) {
        check.section("컴퓨터 상태: 메뉴")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("deskpet-load-\(UUID().uuidString).json")
        let settings = PetSettings(store: JSONFileSettingsStore(fileURL: file))
        settings.menuLanguage = .korean
        let monitor = LoadMonitor(source: ScriptedLoad(), framesPerSecond: 15)
        let menu = AppMenu(settings: settings, roster: PetRoster(), host: MacHost.shared, lineup: { [] },
                           collection: { .info("도감") }, load: monitor, handlers: [])
        menu.applySettingsToPets()
        let run = MenuText.runInMenuBar.text(in: .korean), show = MenuText.showLoadNumbers.text(in: .korean)
        check.expect(!monitor.runs && !monitor.showsNumbers && menu.loadRows().isEmpty
                     && menu.nodes().find(run)?.checked == false && menu.nodes().find(show)?.checked == false, "둘 다 기본 꺼짐")
        menu.perform(.toggle(.menuBarRunner))
        check.expect(settings.runsInMenuBar && monitor.runs && !monitor.showsNumbers && menu.nodes().find(run)?.checked == true, "달리기만 켬")
        menu.perform(.toggle(.loadNumbers))
        let nodes = menu.nodes()
        check.expect(settings.showsLoadNumbers && monitor.showsNumbers && nodes[1].title == "CPU --" && nodes[1].live == .cpu && nodes[2].live == .memory,
                     "수치를 켜면 머리줄 아래 두 줄", "\(nodes[1].title), \(nodes[2].title)")
        check.expect(PetSettings(store: JSONFileSettingsStore(fileURL: file)).showsLoadNumbers, "저장됨")
    }

    // MARK: - Helpers

    private static func near(_ value: Double?, _ expected: Double) -> Bool { value.map { abs($0 - expected) < 0.001 } ?? false }

    private static func dot(x: Int, y: Int) -> PremultipliedImage {
        var bgra = [UInt8](repeating: 0, count: 400)
        for channel in 0..<4 { bgra[(y * 10 + x) * 4 + channel] = 255 }
        return PremultipliedImage(width: 10, height: 10, bgra: bgra)
    }

    private static func visible(_ image: PremultipliedImage) -> [Int] {
        (0..<image.width * image.height).filter { image.bgra[$0 * 4 + 3] > 0 }
    }

    /// 걷기 8장, 잠 2장짜리 모습
    private final class Walker: PetAppearance {
        let name = "Walker"
        let body = BodyMetrics.fullFrame
        let skillStyle = SkillStyle.bigJump
        func supports(_ kind: AnimationKind) -> Bool { true }
        func cycleDuration(of kind: AnimationKind, facing: Facing) -> TimeInterval { 1 }
        func frameCount(of kind: AnimationKind, facing: Facing) -> Int { kind == .walk ? 8 : 2 }
    }

    private final class MacHost: AppMenuHost {
        static let shared = MacHost()
        var usageSummary: String? { nil }
        var calendarAccessDenied: Bool { false }
        func settingChanged(_ command: MenuCommand) {}
        func run(_ action: PlatformAction) {}
    }
}

/// This object is responsible for a pretend computer whose CPU time moves only as told.
private final class ScriptedLoad: LoadSource {
    var fails = false
    private(set) var cpuReads = 0
    private(set) var memoryReads = 0
    private var used = 0.0
    private var idle = 0.0

    func work(_ share: Double, for seconds: Double = 3) {
        used += share * seconds * 1_000_000
        idle += (1 - share) * seconds * 1_000_000
    }

    func cpuTicks() -> CPUTicks? {
        cpuReads += 1
        return fails ? nil : CPUTicks(used: [UInt32(used)], idle: UInt32(idle))
    }

    func memory() -> MemoryUse? {
        memoryReads += 1
        return fails ? nil : MemoryUse(used: 4, total: 8)
    }
}

/// This object is responsible for remembering what the monitor asked to draw.
private final class RecordedDisplay: LoadDisplay {
    private(set) var poses: [RunnerPose?] = []
    private(set) var looks: [PetAppearance?] = []
    private(set) var numbers: [LoadNumbers?] = []

    func show(_ pose: RunnerPose?, of look: PetAppearance?) {
        poses.append(pose)
        looks.append(look)
    }

    func show(_ numbers: LoadNumbers?) { self.numbers.append(numbers) }
}
