import Foundation

actor LarkAhead {
    private var children: [String: [Task<LarkRun.Report, any Error>]] = [:]

    init(_ windows: [[LarkNode]]) {
        for window in windows {
            let way = LarkRun.way(window)
            children[way, default: []].append(Task.detached { try await LarkChildren.run(way, batch: windows.count) })
        }
    }

    init<First, Second>(_ first: [First], _ second: [Second], window: (First, Second) throws -> [LarkNode]) {
        self.init(first.flatMap { one in second.compactMap { try? window(one, $0) } })
    }

    func run(_ nodes: [LarkNode]) async throws -> LarkRun.Report {
        let way = LarkRun.way(nodes)
        guard let child = children[way]?.popLast() else { return LarkRun.ended(try await LarkChildren.run(way, batch: 1)) }
        return LarkRun.ended(try await child.value)
    }
}

enum LarkChildren {
    private static let places = Places(4)
    private static let queue = DispatchQueue(label: "com.allinoneime.tests.lark-children", attributes: .concurrent)

    static func run(_ way: String, batch: Int) async throws -> LarkRun.Report {
        await places.take(batch: batch)
        let result = await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: Result { try WebViewApps079SelectionChild.run(way) }) }
        }
        await places.giveBack()
        return try result.get()
    }

    private actor Places {
        private var free: Int
        private var waiting: [(batch: Int, turn: CheckedContinuation<Void, Never>)] = []

        init(_ count: Int) { free = count }

        func take(batch: Int) async {
            if free > 0 {
                free -= 1
            } else {
                await withCheckedContinuation { waiting.append((batch, $0)) }
            }
        }

        func giveBack() {
            if let smallest = waiting.indices.min(by: { waiting[$0].batch < waiting[$1].batch }) {
                waiting.remove(at: smallest).turn.resume()
            } else {
                free += 1
            }
        }
    }
}
