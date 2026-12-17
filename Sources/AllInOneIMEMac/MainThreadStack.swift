import Darwin
import Foundation

/// The main thread's stack as its frame pointers chain it, read from another thread (`MainThreadWatchdog`'s) without
/// stopping it: no thread_suspend, as a watchdog that stopped the main thread while it held a lock the watchdog then
/// needed (malloc's, dyld's) would freeze it for good. So it is best effort: read while the main thread waits (a
/// stall), the chain holds still and reads as `sample` shows it; read while it runs, frames may be stale or cut short.
/// Each step is checked against the main thread's stack, and memory is read with vm_read_overwrite, which fails
/// instead of faulting. A leaf function's caller (its return address still in a register) isn't in it.
public struct MainThreadStack: Sendable {
    private let port: mach_port_t
    private let top: UInt
    private let bottom: UInt

    /// The stack of the thread this is made on: the main thread.
    @MainActor
    public init() {
        let main = pthread_self()
        port = pthread_mach_thread_np(main)
        top = UInt(bitPattern: pthread_get_stackaddr_np(main))
        bottom = top - UInt(pthread_get_stacksize_np(main))
    }

    /// Up to `limit` return addresses, the innermost first: the program counter, then each frame's. Empty where the
    /// registers can't be read. Any thread.
    public func addresses(limit: Int = 64) -> [UInt] {
        Self.addresses(of: port, limit: limit) { _ in bottom...top }
    }

    /// Up to `limit` return addresses of `port`'s thread, the innermost first, each frame record within the stack
    /// `stack` tells for the frame pointer the registers have (`ThreadTops`, which doesn't know another thread's stack).
    static func addresses(of port: mach_port_t, limit: Int, stack: (UInt) -> ClosedRange<UInt>) -> [UInt] {
        guard limit > 0, let (pc, fp) = registers(of: port) else { return [] }
        let bounds = stack(fp)
        var found = [strip(pc)]
        var frame = fp
        while found.count < limit, bounds.contains(frame), bounds.upperBound - frame >= 16, frame % 8 == 0,
              let (next, back) = record(at: frame) {
            guard back != 0 else { break }
            found.append(strip(back))
            guard next > frame else { break }  // the chain only goes up the stack
            frame = next
        }
        return found
    }

    /// The program counter and frame pointer of `port`'s thread (thread_get_state holds it only for the read).
    private static func registers(of port: mach_port_t) -> (pc: UInt, fp: UInt)? {
        #if arch(arm64)
        var state = arm_thread_state64_t()
        let read = Self.state(of: port, flavor: ARM_THREAD_STATE64, into: &state)
        return read ? (UInt(state.__pc), UInt(state.__fp)) : nil
        #elseif arch(x86_64)
        var state = x86_thread_state64_t()
        let read = Self.state(of: port, flavor: x86_THREAD_STATE64, into: &state)
        return read ? (UInt(state.__rip), UInt(state.__rbp)) : nil
        #else
        return nil
        #endif
    }

    private static func state<State>(of port: mach_port_t, flavor: Int32, into state: inout State) -> Bool {
        var count = mach_msg_type_number_t(MemoryLayout<State>.size / MemoryLayout<natural_t>.size)
        return withUnsafeMutablePointer(to: &state) {
            $0.withMemoryRebound(to: natural_t.self, capacity: Int(count)) { thread_get_state(port, flavor, $0, &count) }
        } == KERN_SUCCESS
    }

    /// The frame record at `address`: the caller's frame pointer and the return address.
    private static func record(at address: UInt) -> (UInt, UInt)? {
        var record: (UInt, UInt) = (0, 0)
        var size: vm_size_t = 0
        let result = withUnsafeMutableBytes(of: &record) { buffer in
            vm_read_overwrite(mach_task_self_, vm_address_t(address), vm_size_t(buffer.count),
                              vm_address_t(UInt(bitPattern: buffer.baseAddress)), &size)
        }
        return result == KERN_SUCCESS && size == MemoryLayout<(UInt, UInt)>.size ? record : nil
    }

    /// `address` without the pointer authentication code arm64e's frames sign their return addresses with (user
    /// addresses fit in 47 bits).
    private static func strip(_ address: UInt) -> UInt { address & 0x0000_7FFF_FFFF_FFFF }

    /// `addresses` as `sample` names them: "image symbol + offset", or "image + offset" where no symbol is told.
    public static func symbols(_ addresses: [UInt]) -> [String] {
        addresses.map { address in
            var info = Dl_info()
            guard dladdr(UnsafeRawPointer(bitPattern: address), &info) != 0 else { return String(format: "0x%lx", address) }
            let image = info.dli_fname.map { URL(fileURLWithPath: String(cString: $0)).lastPathComponent } ?? "?"
            if let name = info.dli_sname, let start = info.dli_saddr {
                return "\(image) \(String(cString: name)) + \(address &- UInt(bitPattern: start))"
            }
            return "\(image) + 0x\(String(address &- UInt(bitPattern: info.dli_fbase), radix: 16))"
        }
    }
}
