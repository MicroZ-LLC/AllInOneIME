import Darwin
import Foundation

public struct ThreadTop: Sendable, Equatable {
    public var name: String
    public var id: UInt64
    public var isMain: Bool
    public var running: Bool
    public var frames: [UInt]
}

public enum ThreadTops {
    static let stackSpan: UInt = 8 << 20

    public static func read(frames: Int = 5) -> [ThreadTop] {
        var list: thread_act_array_t?
        var count: mach_msg_type_number_t = 0
        guard task_threads(mach_task_self_, &list, &count) == KERN_SUCCESS, let list else { return [] }
        let ports = (0..<Int(count)).map { list[$0] }
        defer {
            for port in ports { mach_port_deallocate(mach_task_self_, port) }
            vm_deallocate(
                mach_task_self_, vm_address_t(UInt(bitPattern: list)),
                vm_size_t(Int(count) * MemoryLayout<thread_act_t>.stride))
        }
        var own: UInt64 = 0
        pthread_threadid_np(nil, &own)
        let threads = ports.compactMap { port in info(port).map { (port, $0) } }
        let mainID = threads.map(\.1.id).min()
        return threads.filter { $0.1.id != own }.map { port, info in
            let addresses = MainThreadStack.addresses(of: port, limit: frames) { fp in
                fp...(UInt.max - fp > stackSpan ? fp + stackSpan : UInt.max)
            }
            return ThreadTop(
                name: info.name.isEmpty ? "thread \(info.id)" : info.name, id: info.id, isMain: info.id == mainID,
                running: info.running, frames: addresses)
        }
    }

    public static func lines(_ tops: [ThreadTop]) -> [String] {
        tops.map { top in
            "\(top.name)\(top.running ? " (running)" : ""): " + MainThreadStack.symbols(top.frames).joined(separator: " ← ")
        }
    }

    private static func info(_ port: thread_act_t) -> (id: UInt64, name: String, running: Bool)? {
        var identifier = thread_identifier_info_data_t()
        var extended = thread_extended_info_data_t()
        guard threadInfo(port, THREAD_IDENTIFIER_INFO, into: &identifier),
            threadInfo(port, THREAD_EXTENDED_INFO, into: &extended)
        else { return nil }
        let name = withUnsafeBytes(of: extended.pth_name) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        return (identifier.thread_id, name, extended.pth_run_state == TH_STATE_RUNNING)
    }

    private static func threadInfo<Info>(_ port: thread_act_t, _ flavor: Int32, into info: inout Info) -> Bool {
        var count = mach_msg_type_number_t(MemoryLayout<Info>.stride / MemoryLayout<natural_t>.stride)
        return withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { thread_info(port, thread_flavor_t(flavor), $0, &count) }
        } == KERN_SUCCESS
    }
}
