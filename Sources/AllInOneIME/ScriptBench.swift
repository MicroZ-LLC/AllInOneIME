import AllInOneIMECore
import Foundation

struct ScriptRow: Identifiable, Equatable {
    enum Shown: Equatable {
        case waiting
        case running
        case result(String)
        case refused(String)
    }

    enum Verdict { case unseen, right, wrong }

    let id = UUID()
    var typed = ""
    var wanted: String?
    var earlier: String?
    var shown = Shown.waiting

    var result: String? {
        if case let .result(result) = shown { return result }
        return nil
    }

    var isBlank: Bool { typed.allSatisfy(\.isWhitespace) }

    var check: ScriptCheck? {
        guard let wanted, !isBlank, !wanted.allSatisfy(\.isWhitespace) else { return nil }
        return ScriptCheck(typed: typed, wanted: wanted)
    }

    var verdict: Verdict {
        guard wanted != nil else { return .unseen }
        guard let check else { return .wrong }
        switch shown {
        case .waiting, .running: return .unseen
        case .refused: return .wrong
        case let .result(result): return check.holds(result) ? .right : .wrong
        }
    }
}

@MainActor
final class ScriptBench: ObservableObject {
    typealias Attempt = @Sendable (ScriptDraft, String) async -> ScriptRow.Shown

    @Published private(set) var rows: [ScriptRow] = []
    private var draft: ScriptDraft?
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private let attempt: Attempt

    init(attempt: @escaping Attempt) { self.attempt = attempt }

    var runsAsYouType: Bool { draft?.hosts.isEmpty == true }
    var needsReturn: Bool { draft?.hosts.isEmpty == false }
    var canAdd: Bool { rows.count < ScriptCheck.most }
    var held: [ScriptCheck] { rows.compactMap(\.check) }
    var toFix: [ScriptCheck] { rows.filter { $0.verdict != .right }.compactMap(\.check) }
    var wrong: [ScriptCheck] { rows.filter { $0.verdict == .wrong }.compactMap(\.check) }

    func count(_ verdict: ScriptRow.Verdict) -> Int { rows.filter { !$0.isBlank && $0.verdict == verdict }.count }

    func fill(_ rows: [ScriptRow], draft: ScriptDraft) {
        stop()
        (self.rows, self.draft) = (rows, draft)
    }

    func use(_ draft: ScriptDraft) {
        self.draft = draft
        for row in rows { run(row.id) }
    }

    func add() {
        guard canAdd else { return }
        rows.append(ScriptRow())
    }

    func remove(_ id: UUID) {
        tasks.removeValue(forKey: id)?.cancel()
        rows.removeAll { $0.id == id }
    }

    func type(_ typed: String, in id: UUID) {
        guard let index = index(id), rows[index].typed != typed else { return }
        (rows[index].typed, rows[index].wanted, rows[index].earlier) = (typed, nil, nil)
        if runsAsYouType { return run(id, after: 0.2) }
        tasks[id]?.cancel()
        rows[index].shown = .waiting
    }

    func submit(_ id: UUID) {
        guard index(id).map({ rows[$0].shown }) == .waiting else { return }
        run(id)
    }

    func markRight(_ id: UUID) {
        guard let index = index(id), let result = rows[index].result else { return }
        (rows[index].wanted, rows[index].earlier) = (result, nil)
    }

    func markWrong(_ id: UUID) {
        guard let index = index(id), rows[index].verdict != .wrong else { return }
        (rows[index].wanted, rows[index].earlier) = ("", nil)
    }

    func want(_ wanted: String, in id: UUID) {
        guard let index = index(id) else { return }
        rows[index].wanted = wanted
    }

    func setAsideRight() {
        for index in rows.indices where rows[index].verdict == .right {
            (rows[index].earlier, rows[index].wanted) = (rows[index].wanted, nil)
        }
    }

    func takeBack() {
        for index in rows.indices where rows[index].earlier != nil && rows[index].wanted == nil {
            (rows[index].wanted, rows[index].earlier) = (rows[index].earlier, nil)
        }
    }

    func stop() {
        for task in tasks.values { task.cancel() }
        tasks = [:]
        for index in rows.indices where rows[index].shown == .running { rows[index].shown = .waiting }
    }

    private func index(_ id: UUID) -> Int? { rows.firstIndex { $0.id == id } }

    private func run(_ id: UUID, after delay: TimeInterval = 0) {
        tasks[id]?.cancel()
        guard let index = index(id), let draft, !rows[index].isBlank else {
            if let index = index(id) { rows[index].shown = .waiting }
            return
        }
        rows[index].shown = .running
        let (attempt, typed) = (attempt, rows[index].typed)
        tasks[id] = Task { [weak self] in
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            let shown = await attempt(draft, typed)
            guard !Task.isCancelled else { return }
            self?.finished(id, shown)
        }
    }

    private func finished(_ id: UUID, _ shown: ScriptRow.Shown) {
        tasks[id] = nil
        guard let index = index(id) else { return }
        rows[index].shown = shown
        guard let earlier = rows[index].earlier, let result = rows[index].result,
              ScriptCheck(typed: rows[index].typed, wanted: earlier).holds(result) else { return }
        (rows[index].wanted, rows[index].earlier) = (earlier, nil)
    }
}
