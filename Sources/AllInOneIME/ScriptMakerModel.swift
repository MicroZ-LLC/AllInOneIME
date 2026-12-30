import AllInOneIMECore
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

    typealias Install = @Sendable (ScriptDraft, ScriptIdea, MadeScripts.Made?) throws -> InstalledPlugin

    @Published var wish: String
    @Published var typed: String
    @Published var wanted: String
    @Published var change = ""
    @Published private(set) var phase = Phase.asking
    @Published private(set) var problem: String?
    let editing: MadeScripts.Made?
    let provider: Provider
    private let maker: ScriptMaker
    private let taken: Set<String>
    private let place: Install
    private var allowed: Set<String> = []
    private var lastReady: ScriptMaker.Ready?
    private var making: ScriptMaker.Work?
    private var task: Task<Void, Never>?

    init(editing: MadeScripts.Made? = nil, provider: Provider, maker: ScriptMaker, taken: Set<String>, place: @escaping Install) {
        (self.editing, self.provider, self.maker, self.taken, self.place) = (editing, provider, maker, taken, place)
        (wish, typed, wanted) = (editing?.idea.wish ?? "", editing?.idea.typed ?? "", editing?.idea.wanted ?? "")
    }

    private var idea: ScriptIdea { ScriptIdea(wish: wish, typed: typed, wanted: wanted) }
    private var latest: ScriptDraft? { lastReady?.draft ?? editing?.draft }
    private var isChange: Bool { latest != nil }
    private var resting: Phase { lastReady.map(Phase.ready) ?? .asking }

    var cannotWrite: String? { provider == .apple ? UIText.describe(ScriptMaker.Failure.onDeviceOnly) : nil }

    var canAsk: Bool {
        guard cannotWrite == nil else { return false }
        return isChange ? !change.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty : idea.problem != .empty
    }

    var isWorking: Bool {
        switch phase {
        case .working, .installing: true
        case .asking, .network, .ready: false
        }
    }

    func ask() {
        guard canAsk, !isWorking else { return }
        let work = ScriptMaker.Work(idea: idea, change: isChange ? change : nil, current: latest, taken: taken, allowed: allowed)
        start(work, step: .writing) { [maker] in try await maker.make(work, progress: $0) }
    }

    func allow() {
        guard case let .network(draft) = phase, let work = making else { return }
        allowed.formUnion(draft.hosts)
        start(work, step: .trying) { [maker] in try await maker.proceed(with: draft, work, progress: $0) }
    }

    func refuse() {
        guard case .network = phase else { return }
        phase = resting
    }

    func stop() {
        task?.cancel()
        task = nil
        if case .working = phase { phase = resting }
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
        case let .ready(ready):
            lastReady = ready
            change = ""
            phase = .ready(ready)
        }
    }

    private func failed(_ error: Error) {
        problem = UIText.describe(error)
        phase = resting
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

extension SettingsModel {
    func scriptMaker(editing: MadeScripts.Made? = nil) -> ScriptMakerModel {
        let scripts = MadeScripts(directory: pluginsFolder)
        return ScriptMakerModel(editing: editing, provider: config.provider, maker: .live(config: config), taken: takenCommandNames) { draft, idea, old in
            guard let old else { return try scripts.install(draft, idea: idea) }
            return try scripts.replace(old, with: draft)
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
