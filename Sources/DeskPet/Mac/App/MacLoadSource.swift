import Darwin
import Foundation

/// This object is responsible for reading the Mac's total CPU ticks, memory in use and memory pressure
/// from the kernel. It needs no permission and never looks at single apps.
final class MacLoadSource: LoadSource {
    func cpuTicks() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        // 순서: 사용자, 시스템, 쉼, 우선순위 낮춘 사용자
        let ticks = info.cpu_ticks
        return CPUTicks(used: [ticks.0, ticks.1, ticks.3], idle: ticks.2)
    }

    /// 앱 메모리 + 고정 + 압축. 언제든 비울 수 있는 파일 캐시는 뺌
    func memory() -> MemoryUse? {
        var info = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        let app = UInt64(info.internal_page_count) - min(UInt64(info.purgeable_count), UInt64(info.internal_page_count))
        let pages = app + UInt64(info.wire_count) + UInt64(info.compressor_page_count)
        return MemoryUse(used: pages * UInt64(getpagesize()), total: ProcessInfo.processInfo.physicalMemory, pressure: pressure())
    }

    private func pressure() -> MemoryUse.Pressure {
        var level: Int32 = 1
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 else { return .normal }
        switch level {
        case 4: return .critical
        case 2: return .warning
        default: return .normal
        }
    }
}
