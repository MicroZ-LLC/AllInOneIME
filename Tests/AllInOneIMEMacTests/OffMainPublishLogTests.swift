import AllInOneIMEMac
import Combine
import Foundation
import Testing

@MainActor
struct OffMainPublishLogTests {
    final class WatchedSampleModel: ObservableObject, @unchecked Sendable {
        @Published var count = 0
    }

    final class Told: @unchecked Sendable {
        private let lock = NSLock()
        private var reports: [(text: String, thread: String?)] = []

        func add(_ text: String) {
            let thread = Thread.isMainThread ? "main" : Thread.current.name
            lock.withLock { reports.append((text, thread)) }
        }

        var all: [(text: String, thread: String?)] { lock.withLock { reports } }
    }

    nonisolated static func onThread(_ name: String, _ send: @escaping @Sendable () -> Void) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let thread = Thread {
                send()
                done.resume()
            }
            thread.name = name
            thread.start()
        }
    }

    @inline(never)
    nonisolated static func incrementedElsewhere(_ model: WatchedSampleModel) {
        model.count += 1
    }

    @Test func aChangeSentOnTheMainThreadIsNotTold() {
        let told = Told(), model = WatchedSampleModel()
        let watch = OffMainPublishLog.watch(model) { told.add($0) }
        model.count = 1
        model.objectWillChange.send()
        #expect(told.all.isEmpty, "\(told.all)")
        watch.cancel()
    }

    @Test func theFirstSentOffTheMainThreadIsToldOnItsThreadWithTheTypeAndTheStack() async throws {
        let told = Told(), model = WatchedSampleModel()
        let watch = OffMainPublishLog.watch(model) { told.add($0) }
        model.count = 1
        await Self.onThread("off-main-publisher") { Self.incrementedElsewhere(model) }
        let report = try #require(told.all.first, "nothing told")
        #expect(told.all.count == 1)
        #expect(report.thread == "off-main-publisher", "told on \(report.thread ?? "an unnamed thread")")
        #expect(report.text.contains("WatchedSampleModel"), "\(report.text)")
        #expect(report.text.contains("off-main-publisher"), "the thread isn't named: \(report.text)")
        #expect(report.text.contains("incrementedElsewhere") && report.text.contains("__NSThread__start__"),
                "the sending stack isn't told: \(report.text)")
        watch.cancel()
    }

    @Test func onlyOnceAWatchHoweverManyFollow() async {
        let told = Told(), other = Told(), model = WatchedSampleModel()
        let watch = OffMainPublishLog.watch(model) { told.add($0) }
        for name in ["first-publisher", "second-publisher"] {
            await Self.onThread(name) {
                for _ in 0..<5 { model.objectWillChange.send() }
                model.count += 1
            }
        }
        #expect(told.all.count == 1, "\(told.all.map(\.thread))")
        #expect(told.all.first?.thread == "first-publisher")
        let again = OffMainPublishLog.watch(model) { other.add($0) }
        await Self.onThread("third-publisher") { model.count += 1 }
        #expect(told.all.count == 1)
        #expect(other.all.map(\.thread) == ["third-publisher"])
        watch.cancel()
        again.cancel()
    }

    @Test func aCancelledWatchTellsNothingAndWatchedKeepsTheModel() async {
        let told = Told(), model = WatchedSampleModel()
        OffMainPublishLog.watch(model) { told.add($0) }.cancel()
        await Self.onThread("after-cancel") { model.count += 1 }
        #expect(told.all.isEmpty)
        #expect(OffMainPublishLog.watched(model) === model)
    }
}
