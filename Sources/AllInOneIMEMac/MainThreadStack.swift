import Darwin
import Foundation

public struct MainThreadStack: Sendable {
    private let port: mach_port_t
    private let top: UInt
    private let bottom: UInt

    @MainActor
    public init() {
        let main = pthread_self()
        port = pthread_mach_thread_np(main)
        top = UInt(bitPattern: pthread_get_stackaddr_np(main))
        bottom = top - UInt(pthread_get_stacksize_np(main))
    }

    public func addresses(limit: Int = 64) -> [UInt] {
        Self.addresses(of: port, limit: limit) { _ in bottom...top }
    }

    static func addresses(of port: mach_port_t, limit: Int, stack: (UInt) -> ClosedRange<UInt>) -> [UInt] {
        guard limit > 0, let (pc, fp) = registers(of: port) else { return [] }
        let bounds = stack(fp)
        var found = [strip(pc)]
        var frame = fp
        while found.count < limit, bounds.contains(frame), bounds.upperBound - frame >= 16, frame % 8 == 0,
              let (next, back) = record(at: frame) {
            guard back != 0 else { break }
            found.append(strip(back))
            guard next > frame else { break }
            frame = next
        }
        return found
    }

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

    private static func record(at address: UInt) -> (UInt, UInt)? {
        var record: (UInt, UInt) = (0, 0)
        var size: vm_size_t = 0
        let result = withUnsafeMutableBytes(of: &record) { buffer in
            vm_read_overwrite(mach_task_self_, vm_address_t(address), vm_size_t(buffer.count),
                              vm_address_t(UInt(bitPattern: buffer.baseAddress)), &size)
        }
        return result == KERN_SUCCESS && size == MemoryLayout<(UInt, UInt)>.size ? record : nil
    }

    private static func strip(_ address: UInt) -> UInt { address & 0x0000_7FFF_FFFF_FFFF }

    public static func symbols(_ addresses: [UInt], areAllReturns: Bool = false) -> [String] {
        addresses.enumerated().map { index, address in
            let call = index > 0 || areAllReturns ? address &- 1 : address
            var info = Dl_info()
            guard dladdr(UnsafeRawPointer(bitPattern: call), &info) != 0 else { return String(format: "0x%lx", address) }
            let image = info.dli_fname.map { URL(fileURLWithPath: String(cString: $0)).lastPathComponent } ?? "?"
            let offset = call &- UInt(bitPattern: info.dli_fbase)
            guard let start = info.dli_saddr, start != info.dli_fbase, let name = info.dli_sname else {
                return UnnamedFrame.text(image: image, offset: Int(bitPattern: offset))
            }
            return "\(image) \(String(cString: name)) + \(address &- UInt(bitPattern: start))"
        }
    }
}
