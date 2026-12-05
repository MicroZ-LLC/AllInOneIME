import Combine
import Darwin
import Foundation
import IOKit.ps

// The menu bar panel's readings of the Mac itself, for its right column (`SystemColumn`): the CPU and the memory every
// few seconds, the battery every 30 s and when a power source changes (read off the main thread), and the clock on the
// minute, only while the panel is down (`FloatingPanel` starts and stops them). Nothing here needs a permission, an
// entitlement or a setting; nothing is written anywhere and nothing leaves the Mac: the last minute's samples are kept
// in memory, for the sparklines.

/// A started timer: what stops it (`Timer` is one; tests pass their own).
protocol PanelTimer: AnyObject {
    func invalidate()
}

extension Timer: PanelTimer {}

/// Starts a repeating timer: `fire` after `first` seconds, then every `every` seconds, until it's invalidated.
typealias PanelSchedule = @MainActor (_ first: TimeInterval, _ every: TimeInterval, _ fire: @escaping @MainActor () -> Void)
    -> any PanelTimer

enum PanelTimers {
    /// On the main run loop, in its common modes: it goes on while a scroll in the panel tracks.
    @MainActor
    static func mainRunLoop(first: TimeInterval, every: TimeInterval, fire: @escaping @MainActor () -> Void) -> any PanelTimer {
        let timer = Timer(fire: Date().addingTimeInterval(first), interval: every, repeats: true) { _ in
            MainActor.assumeIsolated { fire() }
        }
        timer.tolerance = min(every / 10, 0.5)
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

/// The internal battery: how full it is and whether it's charging.
struct BatteryReading: Equatable, Sendable {
    /// 0…1.
    var fraction: Double
    var charging: Bool
}

/// What the panel reads of the Mac (`MachSystemSampler`); the self-test and `--showcase` pass fixed readings.
protocol SystemSampling {
    /// The CPU's ticks since the Mac started, every core's: busy (user, system and nice) and in all (busy and idle).
    func cpuTicks() -> (busy: UInt64, total: UInt64)?
    /// The memory used (as Activity Monitor counts it: `MachSystemSampler.memory`) and installed, in bytes.
    func memory() -> (used: UInt64, total: UInt64)?
    /// The internal battery; nil without one (a Mac mini, an iMac, a UPS only) or when it can't be read. Called off the
    /// main thread (`SystemMetrics`' serial queue, one read at a time): it must be safe there.
    func battery() -> BatteryReading?
    /// Calls `changed` on the main thread whenever a power source changes (plugged in, unplugged, charged a step), until
    /// the token it returns is invalidated; nil: nothing is watched (the default).
    func watchPowerSources(_ changed: @escaping @MainActor () -> Void) -> (any PanelTimer)?
}

extension SystemSampling {
    func watchPowerSources(_ changed: @escaping @MainActor () -> Void) -> (any PanelTimer)? { nil }
}

/// The Mac's own counters: the kernel's (Mach) for the CPU and the memory, IOKit's power sources for the battery. Each is
/// a quick call to the kernel or to powerd, no file or network.
struct MachSystemSampler: SystemSampling {
    /// One send right to the host, kept: `mach_host_self()` adds a reference each time it's called.
    private static let host = mach_host_self()

    func cpuTicks() -> (busy: UInt64, total: UInt64)? {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(Self.host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return nil }
        // In the order CPU_STATE_USER, CPU_STATE_SYSTEM, CPU_STATE_IDLE, CPU_STATE_NICE.
        let (user, system, idle, nice) = load.cpu_ticks
        let busy = UInt64(user) + UInt64(system) + UInt64(nice)
        return (busy, busy + UInt64(idle))
    }

    /// "Memory used" as Activity Monitor defines it: App Memory + Wired + Compressed, that is (internal pages − purgeable
    /// pages + wire_count + compressor_page_count) × the page size, of the memory installed (hw.memsize). What files
    /// cached and free pages hold isn't used: macOS gives it back as soon as an app asks.
    func memory() -> (used: UInt64, total: UInt64)? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(Self.host, HOST_VM_INFO64, $0, &count) }
        }
        var pageSize: vm_size_t = 0
        var total: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard result == KERN_SUCCESS, host_page_size(Self.host, &pageSize) == KERN_SUCCESS,
              sysctlbyname("hw.memsize", &total, &size, nil, 0) == 0, total > 0 else { return nil }
        let anonymous = UInt64(stats.internal_page_count)
        let app = anonymous - min(UInt64(stats.purgeable_count), anonymous)
        let pages = app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return (pages * UInt64(pageSize), total)
    }

    /// The first power source of the type InternalBattery: a UPS or a Bluetooth device's battery is none of the Mac's.
    func battery() -> BatteryReading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  description[kIOPSIsPresentKey] as? Bool ?? true,
                  let current = description[kIOPSCurrentCapacityKey] as? Int,
                  let capacity = description[kIOPSMaxCapacityKey] as? Int, capacity > 0 else { continue }
            return BatteryReading(fraction: SystemMetrics.clamp(Double(current) / Double(capacity)),
                                  charging: description[kIOPSIsChargingKey] as? Bool ?? false)
        }
        return nil
    }

    /// IOKit's power source notification, on the main run loop.
    func watchPowerSources(_ changed: @escaping @MainActor () -> Void) -> (any PanelTimer)? {
        PowerSourceWatch(changed)
    }
}

/// IOKit's notification that a power source changed (`IOPSNotificationCreateRunLoopSource`), on the main run loop until
/// it's invalidated.
private final class PowerSourceWatch: PanelTimer {
    private let changed: @MainActor () -> Void
    private var source: CFRunLoopSource?

    init?(_ changed: @escaping @MainActor () -> Void) {
        self.changed = changed
        // Unretained: the source goes (invalidated) before this does, so IOKit never calls back into a freed watch.
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let watch = Unmanaged<PowerSourceWatch>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { watch.changed() }  // the main run loop's
        }, context)?.takeRetainedValue() else { return nil }
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    deinit { invalidate() }

    func invalidate() {
        guard let source else { return }
        CFRunLoopSourceInvalidate(source)
        self.source = nil
    }
}

/// The CPU, the memory and the battery as the panel shows them, between `start` and `stop` (the panel down and seen): the
/// CPU and the memory sampled every `interval` seconds, the values now, 0…1, and the last `capacity` of each (a minute at
/// 2 s) for the sparklines; the battery read at the start, every `batteryInterval` seconds and when a power source
/// changes, off the main thread (IOKit asks powerd), what it read shown on the main thread. Only memory: nothing is
/// written. `stop` keeps what was read, so the panel opens with it; stopped for longer than the sparklines span, it's no
/// longer the last minute's, and they start anew.
@MainActor
final class SystemMetrics: ObservableObject {
    /// The share of the CPU busy since the sample before; nil until two samples were taken.
    @Published private(set) var cpu: Double?
    /// The share of the memory used (`SystemSampling.memory`).
    @Published private(set) var memory: Double?
    /// Nil without an internal battery: the panel shows no battery ring then. A read that fails changes nothing: the last
    /// good one stays (the ring doesn't flash).
    @Published private(set) var battery: BatteryReading?
    /// The last `capacity` values, oldest first.
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var memoryHistory: [Double] = []

    let interval: TimeInterval
    let capacity: Int
    /// How often the battery is read: it changes slowly, and a power source change is told at once anyway.
    static let batteryInterval: TimeInterval = 30
    private let sampler: any SystemSampling
    private let schedule: PanelSchedule
    private let now: @MainActor () -> Date
    private var timer: (any PanelTimer)?
    /// The samples since `start`: every `batteryTicks`th reads the battery too (30 s at 2 s), on the samples' timer.
    private var ticks = 0
    private var batteryTicks: Int { max(1, Int((Self.batteryInterval / interval).rounded())) }
    /// IOKit's power source notification, between `start` and `stop`.
    private var powerWatch: (any PanelTimer)?
    /// Where the battery is read, one read at a time, off the main thread.
    private let batteryQueue = DispatchQueue(label: "com.allinoneime.panel.battery", qos: .utility)
    /// The CPU's ticks at the last sample: the next sample's CPU is what changed since.
    private var lastTicks: (busy: UInt64, total: UInt64)?
    /// When the last sample was taken.
    private var sampled: Date?

    /// Whether its timer is on (between `start` and `stop`).
    var isRunning: Bool { timer != nil }

    init(sampler: any SystemSampling = MachSystemSampler(), interval: TimeInterval = 2, capacity: Int = 30,
         schedule: @escaping PanelSchedule = PanelTimers.mainRunLoop, now: @escaping @MainActor () -> Date = Date.init) {
        self.sampler = sampler
        self.interval = interval
        self.capacity = max(1, capacity)
        self.schedule = schedule
        self.now = now
    }

    /// A sample now (the first: the CPU needs a second one, `interval` later), then one every `interval`; the battery read
    /// now, then every `batteryInterval` and on a power source change. Started already, it does nothing: there's never
    /// more than one timer.
    func start() {
        guard timer == nil else { return }
        lastTicks = nil  // the CPU while the panel was up last time isn't now's
        // Stopped for longer than the sparklines span (the panel closed a while): what they hold isn't the last minute's.
        if let sampled, now().timeIntervalSince(sampled) > Double(capacity) * interval {
            (cpu, cpuHistory, memoryHistory) = (nil, [], [])
        }
        sample()
        ticks = 0
        timer = schedule(interval, interval) { [weak self] in self?.tick() }
        readBattery()
        powerWatch = sampler.watchPowerSources { [weak self] in
            guard let self, self.isRunning else { return }
            self.readBattery()
        }
    }

    /// No timer any more, no power source watched; the values and the history stay.
    func stop() {
        timer?.invalidate()
        powerWatch?.invalidate()
        (timer, powerWatch) = (nil, nil)
    }

    private func tick() {
        sample()
        ticks += 1
        if ticks % batteryTicks == 0 { readBattery() }
    }

    /// The battery read off the main thread, then shown here. A failed read (nil) changes nothing: the last good value
    /// stays, and a Mac that never read one (no battery) shows none.
    private func readBattery() {
        let sampler = BatterySampler(sampler: sampler)
        batteryQueue.async { [weak self] in
            guard let reading = sampler.sampler.battery() else { return }
            let shown = BatteryReading(fraction: Self.clamp(reading.fraction), charging: reading.charging)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let self, shown != self.battery { self.battery = shown }
                }
            }
        }
    }

    /// One sample, now.
    func sample() {
        sampled = now()
        if let ticks = sampler.cpuTicks() {
            // A counter that went back (it wrapped) gives no value this time.
            if let last = lastTicks, ticks.total > last.total, ticks.busy >= last.busy {
                let value = Self.clamp(Double(ticks.busy - last.busy) / Double(ticks.total - last.total))
                cpu = value
                Self.append(value, to: &cpuHistory, capacity: capacity)
            }
            lastTicks = ticks
        }
        if let read = sampler.memory(), read.total > 0 {
            let value = Self.clamp(Double(read.used) / Double(read.total))
            memory = value
            Self.append(value, to: &memoryHistory, capacity: capacity)
        }
    }

    /// Into 0…1 (nothing that isn't a number: 0).
    nonisolated static func clamp(_ value: Double) -> Double {
        value.isNaN ? 0 : min(1, max(0, value))
    }

    private static func append(_ value: Double, to history: inout [Double], capacity: Int) {
        history.append(value)
        if history.count > capacity { history.removeFirst(history.count - capacity) }
    }
}

/// The sampler, handed to the battery's queue: only its `battery()` is called there, which `SystemSampling` says is safe
/// off the main thread.
private struct BatterySampler: @unchecked Sendable {
    let sampler: any SystemSampling
}

/// The panel's clock: the time now, read again on each new minute between `start` and `stop`. Each next read is timed
/// from the wall clock (the next minute boundary of the time now, not a minute after the last), and the time is read
/// again at once when the Mac's clock is set or the day changes (`NSSystemClockDidChange`, `NSCalendarDayChanged`):
/// the clock set back never shows a minute late.
@MainActor
final class PanelClock: ObservableObject {
    @Published private(set) var date: Date

    private let now: @MainActor () -> Date
    private let schedule: PanelSchedule
    private var timer: (any PanelTimer)?
    /// The time changes it listens to, between `start` and `stop`.
    private var observers: [NSObjectProtocol] = []

    /// Whether its timer is on (between `start` and `stop`).
    var isRunning: Bool { timer != nil }

    init(now: @escaping @MainActor () -> Date = Date.init, schedule: @escaping PanelSchedule = PanelTimers.mainRunLoop) {
        self.now = now
        self.schedule = schedule
        date = now()
    }

    /// The time now, then one timer at the next whole minute (each read schedules the next), and the time changes
    /// listened to. Started already: only the time now.
    func start() {
        refresh()
        guard timer == nil else { return }
        scheduleNextMinute()
        let center = NotificationCenter.default
        for name in [Notification.Name.NSSystemClockDidChange, .NSCalendarDayChanged] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.readAgain() }
            })
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    /// A new minute, the Mac's clock set, or a new day: the time now, and the next minute from it.
    private func readAgain() {
        guard isRunning else { return }
        refresh()
        scheduleNextMinute()
    }

    /// The one timer, at the next whole minute after the time read last. Each time it fires it reads the time and is
    /// made anew from it: a clock set back without a word is on time again by its next minute.
    private func scheduleNextMinute() {
        timer?.invalidate()
        timer = schedule(Self.untilNextMinute(from: date), 60) { [weak self] in self?.readAgain() }
    }

    /// Reads the time again.
    func refresh() {
        date = now()
    }

    /// Seconds from `date` to the next whole minute (a whole minute: 60). Minutes start at the same instants in every
    /// time zone of today's.
    nonisolated static func untilNextMinute(from date: Date) -> TimeInterval {
        let seconds = date.timeIntervalSinceReferenceDate
        return (seconds / 60).rounded(.down) * 60 + 60 - seconds
    }
}
