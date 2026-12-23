import Foundation
import WinSDK

/// This object is responsible for reading the PC's total CPU time and memory in use from Windows.
/// It needs no permission and never looks at single apps.
final class WindowsLoadSource: LoadSource {
    func cpuTicks() -> CPUTicks? {
        var idle = FILETIME(), kernel = FILETIME(), user = FILETIME()
        guard GetSystemTimes(&idle, &kernel, &user) else { return nil }
        // 커널 시간에는 쉬는 시간이 들어 있음
        let resting = Self.milliseconds(idle)
        let working = Self.milliseconds(kernel) &- resting
        return CPUTicks(used: [UInt32(truncatingIfNeeded: working), UInt32(truncatingIfNeeded: Self.milliseconds(user))],
                        idle: UInt32(truncatingIfNeeded: resting))
    }

    func memory() -> MemoryUse? {
        var status = MEMORYSTATUSEX()
        status.dwLength = DWORD(MemoryLayout<MEMORYSTATUSEX>.size)
        guard GlobalMemoryStatusEx(&status) else { return nil }
        return MemoryUse(used: status.ullTotalPhys - min(status.ullAvailPhys, status.ullTotalPhys), total: status.ullTotalPhys)
    }

    /// 100나노초 단위를 밀리초로 줄임 (코어가 많아도 32비트 차이 안에 들게)
    private static func milliseconds(_ time: FILETIME) -> UInt64 {
        (UInt64(time.dwHighDateTime) << 32 | UInt64(time.dwLowDateTime)) / 10_000
    }
}
