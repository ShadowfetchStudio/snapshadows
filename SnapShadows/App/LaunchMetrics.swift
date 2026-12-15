import Darwin
import Foundation

/// Opt-in launch timing for performance runs. Set `SNAPSHADOWS_LAUNCH_LOG=1` to print
/// the time since the process started, measured from the kernel's process start time.
/// Normal launches skip it entirely and nothing is written to disk.
enum LaunchMetrics {
    static let enabled = ProcessInfo.processInfo.environment["SNAPSHADOWS_LAUNCH_LOG"] == "1"

    static func processAge() -> Double? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_starttime
        var now = timeval()
        gettimeofday(&now, nil)
        return Double(now.tv_sec - start.tv_sec) * 1000 + Double(now.tv_usec - start.tv_usec) / 1000
    }

    static func mark(_ stage: String) {
        guard enabled, let age = processAge() else { return }
        FileHandle.standardError.write(Data(String(format: "SNAPSHADOWS_LAUNCH stage=%@ ms=%.1f\n", stage, age).utf8))
    }
}
