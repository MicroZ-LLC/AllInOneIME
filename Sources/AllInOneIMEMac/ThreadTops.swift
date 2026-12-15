import Darwin
import Foundation

/// A thread of the process as `ThreadTops` read it: its name (its pthread name, else "thread <id>"), its system id
/// (`pthread_threadid_np`'s), whether it is the main thread and was running (not waiting) as it was read, and the return
/// addresses of its top frames, the innermost first.
public struct ThreadTop: Sendable, Equatable {
    public var name: String
    public var id: UInt64
    public var isMain: Bool
    public var running: Bool
    public var frames: [UInt]
}

/// The top frames of every thread of the process but the calling one (0.7.8's audit: a stall of the main thread logged
/// with its own stack alone didn't say which thread it waited for). Read as `MainThreadStack` reads the main thread's:
/// no thread stopped, no lock taken (the main thread may hold one), memory read with vm_read_overwrite, so best effort:
/// a thread that runs as it is read may show stale or few frames; one that waits shows where it waits.
public enum ThreadTops {
    /// How far above a thread's frame pointer its frames are looked for (its stack's bounds aren't known from here: the
    /// pthread they're in may be gone by the time they're read): the most a thread's stack is, the main thread's 8 MB.
    static let stackSpan: UInt = 8 << 20

    /// Every thread of the process but the calling one, with at most `frames` frames each. The main thread is the one
    /// made first, so with the lowest id (ids only grow, system-wide); read on the main thread, none is told as it.
    public static func read(frames: Int = 5) -> [ThreadTop] {
        var list: thread_act_array_t?
        var count: mach_msg_type_number_t = 0
        guard task_threads(mach_task_self_, &list, &count) == KERN_SUCCESS, let list else { return [] }
        let ports = (0..<Int(count)).map { list[$0] }
        defer {
            for port in ports { mach_port_deallocate(mach_task_self_, port) }
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: list)),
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
            return ThreadTop(name: info.name.isEmpty ? "thread \(info.id)" : info.name, id: info.id, isMain: info.id == mainID,
                             running: info.running, frames: addresses)
        }
    }

    /// One line each: its name, "(running)" if it was, then its frames as `sample` names them, the innermost first
    /// ("com.apple.NSEventThread: libsystem_kernel.dylib mach_msg2_trap + 8 ← …").
    public static func lines(_ tops: [ThreadTop]) -> [String] {
        tops.map { top in
            "\(top.name)\(top.running ? " (running)" : ""): " + MainThreadStack.symbols(top.frames).joined(separator: " ← ")
        }
    }

    /// `port`'s thread's id, name and whether it runs (thread_info: the kernel's, no lock of the process taken).
    private static func info(_ port: thread_act_t) -> (id: UInt64, name: String, running: Bool)? {
        var identifier = thread_identifier_info_data_t()
        var extended = thread_extended_info_data_t()
        guard threadInfo(port, THREAD_IDENTIFIER_INFO, into: &identifier),
              threadInfo(port, THREAD_EXTENDED_INFO, into: &extended) else { return nil }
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
