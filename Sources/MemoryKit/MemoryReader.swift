// SPDX-License-Identifier: GPL-3.0-or-later
// Derived from Stats (MIT, (c) Serhiy Mytrovtsiy): host_info / host_statistics64 / sysctl reads.
import Darwin

/// Reads system memory with public, unprivileged Mach and sysctl calls. Cheap; safe on any thread.
public enum MemoryReader {
    public static func read() -> MemoryUsage? {
        guard let total = physicalMemory(), let pages = vmPages() else { return nil }
        var level: Int32 = 0
        _ = sysctlValue("kern.memorystatus_vm_pressure_level", &level)
        var memoryLevel: Int32 = -1
        let hasMemoryLevel = sysctlValue("kern.memorystatus_level", &memoryLevel)
        var swap = xsw_usage()
        _ = sysctlValue("vm.swapusage", &swap)
        return MemoryMath.usage(pages: pages, pageSize: UInt64(getpagesize()), total: total,
                                swapUsed: swap.xsu_used, pressureLevel: Int(level),
                                memoryLevel: hasMemoryLevel ? Int(memoryLevel) : nil)
    }

    static func physicalMemory() -> UInt64? {
        var info = host_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_basic_info_data_t>.size / MemoryLayout<integer_t>.size)
        let port = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, port) }
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_info(port, HOST_BASIC_INFO, $0, &count) }
        }
        return kr == KERN_SUCCESS ? info.max_mem : nil
    }

    static func vmPages() -> VMPages? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let port = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, port) }
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(port, HOST_VM_INFO64, $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return nil }
        return VMPages(active: UInt64(stats.active_count), inactive: UInt64(stats.inactive_count),
                       speculative: UInt64(stats.speculative_count), wired: UInt64(stats.wire_count),
                       compressed: UInt64(stats.compressor_page_count), purgeable: UInt64(stats.purgeable_count),
                       external: UInt64(stats.external_page_count))
    }

    /// Reads a fixed-size sysctl; fails if the kernel's size differs from `T`.
    static func sysctlValue<T: BitwiseCopyable>(_ name: String, _ value: inout T) -> Bool {
        var size = MemoryLayout<T>.size
        let ok = withUnsafeMutableBytes(of: &value) { sysctlbyname(name, $0.baseAddress, &size, nil, 0) } == 0
        return ok && size == MemoryLayout<T>.size
    }
}
