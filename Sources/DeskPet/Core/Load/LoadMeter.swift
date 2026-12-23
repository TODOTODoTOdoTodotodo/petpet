import Foundation

/// CPU 누적 시간. 단위는 플랫폼마다 달라도 됨 (차이의 비율만 씀)
struct CPUTicks: Equatable {
    /// 일한 시간의 갈래별 누적 (넘치면 0으로 돌아가는 32비트)
    let used: [UInt32]
    let idle: UInt32

    /// 앞서 읽은 값 뒤로 일한 비율(0~1). 지난 시간이 없으면 nil
    func share(since earlier: CPUTicks) -> Double? {
        // 거꾸로 간 값은 0으로 봄 (윈도우의 쉼 시간은 가끔 조금 되돌아감)
        func passed(_ now: UInt32, _ before: UInt32) -> Double { Double(max(Int32(bitPattern: now &- before), 0)) }
        let busy = zip(used, earlier.used).reduce(0) { $0 + passed($1.0, $1.1) }
        let total = busy + passed(idle, earlier.idle)
        return total > 0 ? busy / total : nil
    }
}

/// 지금 쓰는 메모리 (바이트)
struct MemoryUse: Equatable {
    /// 메모리 압박 (맥만, 윈도우는 늘 보통)
    enum Pressure: Equatable { case normal, warning, critical }

    let used: UInt64
    let total: UInt64
    var pressure: Pressure = .normal

    var share: Double { total > 0 ? min(Double(used) / Double(total), 1) : 0 }
}

/// This object is responsible for reading how busy the whole computer is, as totals only:
/// accumulated CPU time and memory in use, never which app uses them.
protocol LoadSource: AnyObject {
    func cpuTicks() -> CPUTicks?
    func memory() -> MemoryUse?
}

/// This object is responsible for turning raw readings taken every 3 seconds into a steady CPU load (0–1)
/// and the latest memory use, dropping the first reading and any that follow a long gap.
final class LoadMeter {
    static let interval: TimeInterval = 3
    /// 이보다 벌어진 두 값의 차이는 버림 (잠자기에서 깨어남)
    static let longestGap: TimeInterval = 10

    private let source: LoadSource
    private var last: (ticks: CPUTicks, at: TimeInterval)?
    private var lastRead: TimeInterval?
    /// 부드럽게 한 CPU 부하. 아직 모르면 nil
    private(set) var cpu: Double?
    private(set) var memory: MemoryUse?

    init(source: LoadSource) {
        self.source = source
    }

    /// 읽을 때가 됐으면 읽음
    func step(now: TimeInterval, readsMemory: Bool) {
        if let lastRead, now - lastRead < Self.interval { return }
        lastRead = now
        if readsMemory { memory = source.memory() ?? memory }
        guard let ticks = source.cpuTicks() else { return }
        if let last, now - last.at <= Self.longestGap, let share = ticks.share(since: last.ticks) {
            cpu = cpu.map { $0 * 0.5 + share * 0.5 } ?? share
        }
        last = (ticks, now)
    }

    /// 다음 step에서 바로 읽음 (수치 보기를 켠 순간 메모리가 비어 보이지 않게)
    func readSoon() {
        lastRead = nil
    }

    /// 끈 뒤 다시 켤 때 옛 값을 보이지 않게 비움
    func reset() {
        last = nil
        lastRead = nil
        cpu = nil
        memory = nil
    }
}
