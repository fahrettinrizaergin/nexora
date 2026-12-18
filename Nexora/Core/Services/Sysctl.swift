import Darwin
import Foundation

/// `sysctl` / `sysctlbyname` sarmalayıcıları.
enum Sysctl {
    static func integer(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    static func uint64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }

    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return buffer.withUnsafeBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return nil }
            return CStringBuffer.string(from: base, maxLength: size)
        }
    }

    /// Ham `sysctl` çağrısı (KERN_PROC gibi yapısal sorgular için).
    static func query(_ name: inout [Int32], into buffer: UnsafeMutableRawPointer, size: inout Int) -> Bool {
        sysctl(&name, UInt32(name.count), buffer, &size, nil, 0) == 0
    }
}
