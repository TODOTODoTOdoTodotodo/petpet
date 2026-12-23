import Foundation

/// This object is responsible for the CPU and memory numbers as the user reads them:
/// whole percents, gigabytes with one decimal, and the words around them in each menu language.
struct LoadNumbers: Equatable {
    /// 0~100. 아직 모르면 nil
    let cpu: Int?
    let memory: Int?
    /// "31.6 / 36.0 GB"
    let memorySize: String?
    let pressure: MemoryUse.Pressure

    init(cpu: Double?, memory: MemoryUse?) {
        self.cpu = cpu.map(Self.percent)
        self.memory = memory.map { Self.percent($0.share) }
        memorySize = memory.map { "\(Self.gigabytes($0.used)) / \(Self.gigabytes($0.total)) GB" }
        pressure = memory?.pressure ?? .normal
    }

    /// 메뉴 막대의 짧은 글
    var cpuText: String { Self.text(cpu) }
    var memoryText: String { Self.text(memory) }

    func cpuLine() -> String { "CPU \(cpuText)" }

    /// "메모리 88% (31.6 / 36.0 GB), 압박 주의"
    func memoryLine(in language: MenuLanguage) -> String {
        var line = "\(MenuText.memory.text(in: language)) \(memoryText)"
        if let memorySize { line += " (\(memorySize))" }
        switch pressure {
        case .normal: break
        case .warning: line += ", " + MenuText.pressureWarning.text(in: language)
        case .critical: line += ", " + MenuText.pressureCritical.text(in: language)
        }
        return line
    }

    /// 아이콘 설명 "DeskPet, CPU 38%, 메모리 88%"
    func tip(in language: MenuLanguage) -> String {
        "DeskPet, \(cpuLine()), \(MenuText.memory.text(in: language)) \(memoryText)"
    }

    private static func percent(_ share: Double) -> Int { Int((min(max(share, 0), 1) * 100).rounded()) }
    private static func text(_ percent: Int?) -> String { percent.map { "\($0)%" } ?? "--" }
    private static func gigabytes(_ bytes: UInt64) -> String { String(format: "%.1f", Double(bytes) / 1_073_741_824) }
}
