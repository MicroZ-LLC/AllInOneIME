import AllInOneIMECore
import Combine
import SwiftUI

@MainActor
final class ScriptMakerModel: ObservableObject, Identifiable {
    enum Phase: Equatable {
        case asking
        case working(ScriptMaker.Step)
        case network(ScriptDraft)
        case ready(ScriptMaker.Ready)
        case installing(ScriptMaker.Ready)
    }

    struct Version: Equatable {
        var ready: ScriptMaker.Ready
        var said: String
    }

    typealias Install = @Sendable (ScriptDraft, ScriptIdea, MadeScripts.Made?) throws -> InstalledPlugin

    @Published var wish: String
    @Published var typed: String
    @Published var wanted: String
    @Published var change = ""
    @Published private(set) var phase = Phase.asking
    @Published private(set) var problem: String?
    @Published private(set) var versions: [Version] = []
    @Published private(set) var chosen = 0
    let bench: ScriptBench
    let editing: MadeScripts.Made?
    let provider: Provider
    private let maker: ScriptMaker
    private let taken: Set<String>
    private let place: Install
    private var allowed: Set<String> = []
    private var making: ScriptMaker.Work?
    private var task: Task<Void, Never>?
    private var benchChanges: AnyCancellable?

    init(editing: MadeScripts.Made? = nil, provider: Provider, maker: ScriptMaker, taken: Set<String>, place: @escaping Install) {
        (self.editing, self.provider, self.maker, self.taken, self.place) = (editing, provider, maker, taken, place)
        (wish, typed, wanted) = (editing?.idea.wish ?? "", editing?.idea.typed ?? "", editing?.idea.wanted ?? "")
        bench = ScriptBench { await ScriptMakerModel.tried(maker, $0, $1) }
        benchChanges = bench.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
        if let editing { reopen(editing) }
    }

    private var idea: ScriptIdea {
        var held = bench.toKeep
        let example = held.firstIndex { !$0.isRefusal }.map { held.remove(at: $0) } ?? bench.shownExample
        return ScriptIdea(wish: wish, typed: example?.typed ?? typed, wanted: example?.wanted ?? wanted, checks: held.isEmpty ? nil : held)
    }

    private var lastReady: ScriptMaker.Ready? { versions.indices.contains(chosen) ? versions[chosen].ready : nil }
    var latest: ScriptDraft? { lastReady?.draft }
    private var isChange: Bool { latest != nil }
    private var resting: Phase { lastReady.map(Phase.ready) ?? .asking }

    var cannotWrite: String? { provider == .apple ? UIText.describe(ScriptMaker.Failure.onDeviceOnly) : nil }

    var canAsk: Bool {
        guard cannotWrite == nil else { return false }
        return isChange ? !change.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : idea.problem != .empty
    }

    var canFix: Bool { cannotWrite == nil && isChange && !isWorking && !bench.wrong.isEmpty }

    var canInstall: Bool {
        guard case .ready = phase else { return false }
        return editing.map { $0.draft != latest || $0.idea != idea } ?? true
    }

    var asksAgain: Bool { !allowed.isEmpty }

    var isBusy: Bool {
        if case .network = phase { return true }
        return isWorking
    }

    var isWorking: Bool {
        switch phase {
        case .working, .installing: true
        case .asking, .network, .ready: false
        }
    }

    func ask() {
        guard canAsk, !isWorking else { return }
        send(change: isChange ? change : nil, checks: bench.toFix)
    }

    func fix() {
        guard canFix else { return }
        send(change: nil, checks: bench.held)
    }

    private func send(change: String?, checks: [ScriptCheck]) {
        let work = ScriptMaker.Work(idea: idea, change: change, current: latest, checks: checks, taken: taken, allowed: allowed)
        if change != nil { bench.setAsideRight() }
        start(work, step: .writing) { [maker] in try await maker.make(work, progress: $0) }
    }

    func choose(_ version: Int) {
        guard versions.indices.contains(version), version != chosen, !isWorking else { return }
        bench.takeBack()
        chosen = version
        problem = nil
        phase = resting
        bench.use(versions[version].ready.draft)
    }

    func opened() {
        guard editing != nil, versions.count == 1, bench.runsAsYouType, let draft = latest else { return }
        bench.use(draft)
    }

    func closed() {
        stop()
        bench.stop()
    }

    func allow() {
        guard case let .network(draft) = phase, let work = making else { return }
        allowed.formUnion(draft.hosts)
        start(work, step: .trying) { [maker] in try await maker.proceed(with: draft, work, progress: $0) }
    }

    func refuse() {
        guard case .network = phase else { return }
        bench.takeBack()
        phase = resting
    }

    func stop() {
        task?.cancel()
        task = nil
        guard case .working = phase else { return }
        bench.takeBack()
        phase = resting
    }

    func install(then done: @escaping @MainActor (InstalledPlugin) -> Void) {
        guard case let .ready(ready) = phase else { return }
        phase = .installing(ready)
        problem = nil
        let (place, idea, editing) = (place, idea, editing)
        task = Task { [weak self] in
            let outcome = await Self.placed { try place(ready.draft, idea, editing) }
            guard let self else { return }
            switch outcome {
            case let .success(plugin): done(plugin)
            case let .failure(failure):
                self.problem = failure.message
                self.phase = .ready(ready)
            }
        }
    }

    private func start(
        _ work: ScriptMaker.Work, step: ScriptMaker.Step,
        _ make: @escaping @Sendable (@escaping ScriptMaker.Progress) async throws -> ScriptMaker.Outcome
    ) {
        task?.cancel()
        making = work
        problem = nil
        phase = .working(step)
        task = Task { [weak self] in
            do {
                let outcome = try await make { [weak self] step in await self?.show(step) }
                try Task.checkCancellation()
                self?.finished(outcome)
            } catch {
                guard !Task.isCancelled else { return }
                self?.failed(error)
            }
        }
    }

    private func show(_ step: ScriptMaker.Step) {
        guard case .working = phase, !Task.isCancelled else { return }
        phase = .working(step)
    }

    private func finished(_ outcome: ScriptMaker.Outcome) {
        switch outcome {
        case let .needsNetwork(draft): phase = .network(draft)
        case let .ready(ready): add(ready)
        }
    }

    private func add(_ ready: ScriptMaker.Ready) {
        let isFirst = versions.isEmpty
        versions.append(Version(ready: ready, said: isFirst ? wish : making?.change ?? tr("改对标出来的说法", "Fix the marked ones")))
        chosen = versions.count - 1
        change = ""
        phase = .ready(ready)
        guard isFirst else {
            bench.askAgain(about: ready.failing.map(\.check))
            return bench.use(ready.draft)
        }
        let example = ScriptRow(
            typed: ready.example.typed, wanted: ready.matches ? wanted : nil, earlier: ready.matches ? nil : wanted, shown: .result(ready.example.result))
        let others = ready.others.map { ScriptRow(typed: $0.typed, shown: .result($0.result)) }
        bench.fill([example] + others + ready.refused.map { ScriptRow(typed: $0.typed, shown: .refused($0.result)) }, draft: ready.draft)
    }

    private func reopen(_ made: MadeScripts.Made) {
        let example = ScriptMaker.Trial(typed: made.idea.typed, result: made.idea.wanted)
        let ready = ScriptMaker.Ready(draft: made.draft, example: example, matches: true)
        versions = [Version(ready: ready, said: made.idea.wish)]
        phase = .ready(ready)
        let checks = [ScriptCheck(typed: made.idea.typed, wanted: made.idea.wanted)] + (made.idea.checks ?? [])
        bench.fill(checks.map { ScriptRow(typed: $0.typed, wanted: $0.isRefusal ? nil : $0.wanted, refuses: $0.isRefusal) }, draft: made.draft)
        if made.draft.changesByItself { bench.askAgain(about: checks) }
    }

    private func failed(_ error: Error) {
        problem = UIText.describe(error)
        bench.takeBack()
        phase = resting
    }

    private nonisolated static func tried(_ maker: ScriptMaker, _ draft: ScriptDraft, _ typed: String) async -> ScriptRow.Shown {
        do {
            let result = try await maker.trial(draft, typed).result
            return result.isEmpty ? .refused(tr("没有结果", "No result", key: "pluginLibrary.noResult")) : .result(result)
        } catch let CommandRunner.RunError.failed(_, message) where !message.isEmpty {
            return .refused(message)
        } catch {
            return .refused(UIText.describe(error))
        }
    }

    private nonisolated static func placed(_ place: @Sendable () throws -> InstalledPlugin) async
        -> Result<InstalledPlugin, PluginStage.Failure> {
        do {
            return .success(try place())
        } catch {
            return .failure(PluginStage.Failure(message: UIText.describe(error)))
        }
    }
}

extension ScriptDraft {
    var changesByItself: Bool { !hosts.isEmpty || source.contains("Date") }
}

extension SettingsModel {
    func scriptMaker(editing: MadeScripts.Made? = nil) -> ScriptMakerModel {
        let scripts = MadeScripts(directory: pluginsFolder)
        return ScriptMakerModel(editing: editing, provider: config.provider, maker: .live(config: config), taken: takenCommandNames) { draft, idea, old in
            guard let old else { return try scripts.install(draft, idea: idea) }
            return try scripts.replace(old, with: draft, idea: idea)
        }
    }

    var takenCommandNames: Set<String> {
        var taken = Set(Command.builtins.map(\.name) + Addon.all.map(\.id) + plugins.map(\.name) + skippedPlugins.map(\.folder))
        taken.formUnion(config.customCommands.map(\.name) + config.unreadCustomCommandNames + extensionNames.values)
        return Set(taken.map { $0.lowercased() })
    }

    func tookScript(_ plugin: InstalledPlugin, then: @escaping @MainActor () -> Void) {
        if !plugins.contains(where: { $0.name == plugin.name }), config.forgetPlugin(plugin.name) { save() }
        refreshPluginsInBackground {
            LivePlugins.rescan {}
            then()
        }
    }
}
