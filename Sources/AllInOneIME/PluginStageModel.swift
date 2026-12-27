import AllInOneIMECore
import SwiftUI

@MainActor
final class PluginStageModel: ObservableObject {
    typealias Run = @Sendable (InstalledPlugin, String, Config) async -> Result<String, PluginStage.Failure>

    @Published private(set) var stage: PluginStage?
    @Published var asksBeforeAI = false
    private(set) var plugin: InstalledPlugin?
    var config = Config.default
    private var task: Task<Void, Never>?
    private let run: Run

    init(run: @escaping Run = PluginStageModel.runPlugin) { self.run = run }

    var typed: String {
        get { stage?.typed ?? "" }
        set { if let effect = stage?.type(newValue) { perform(effect) } }
    }

    func show(_ item: PluginShelf.Item?, plugin: InstalledPlugin?) {
        guard item != stage?.item || plugin != self.plugin else { return }
        let kept = item.map { $0.id == stage?.item.id && $0.version == stage?.item.version } == true && stage?.mode != .demo ? typed : ""
        self.plugin = plugin
        asksBeforeAI = false
        guard let item else {
            stop()
            return stage = nil
        }
        if let effect = stage?.choose(item) { perform(effect) } else { stage = PluginStage(item) }
        if !kept.isEmpty { typed = kept }
    }

    func submit() {
        guard let stage, stage.mode == .trial, !typed.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if stage.item.type == .prompt { asksBeforeAI = true } else { send() }
    }

    func send() {
        asksBeforeAI = false
        if let effect = stage?.submit() { perform(effect) }
    }

    func leave() {
        asksBeforeAI = false
        stop()
        guard let left = stage, left.running else { return }
        stage = PluginStage(left.item)
    }

    private func stop() {
        task?.cancel()
        task = nil
    }

    private func perform(_ effect: PluginStage.Effect) {
        switch effect {
        case .none: break
        case .cancel: stop()
        case let .runAfter(delay, text, ticket): start(text, ticket: ticket, after: delay)
        case let .run(text, ticket): start(text, ticket: ticket, after: 0)
        }
    }

    private func start(_ text: String, ticket: Int, after delay: TimeInterval) {
        stop()
        guard let plugin else { return }
        let (run, config) = (run, config)
        task = Task { [weak self] in
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            let outcome = await run(plugin, text, config)
            guard !Task.isCancelled else { return }
            self?.stage?.finished(ticket: ticket, outcome)
        }
    }

    nonisolated static func runPlugin(_ plugin: InstalledPlugin, _ text: String, _ config: Config) async -> Result<
        String, PluginStage.Failure
    > {
        do {
            return .success(try await output(of: plugin, text, config))
        } catch {
            return .failure(failure(error))
        }
    }

    nonisolated static func failure(_ error: Error) -> PluginStage.Failure {
        guard case let CommandRunner.RunError.failed(_, message) = error, !message.isEmpty else {
            return PluginStage.Failure(message: UIText.describe(error))
        }
        return PluginStage.Failure(message: tr("插件报错：\(message)", "The plugin says: \(message)"))
    }

    private nonisolated static func output(of plugin: InstalledPlugin, _ text: String, _ config: Config) async throws -> String {
        if plugin.manifest.type == .prompt {
            let command = CustomCommand(
                name: plugin.name, type: .prompt, summary: plugin.manifest.summary?.en, prompt: plugin.manifest.prompt,
                ascii: plugin.manifest.ascii)
            return try await CommandTrial.run(command, sample: text) { try await CommandTrial.ask($0, sample: $1, config: config) }
        }
        var shown = ""
        let updates = PluginRunner.run(
            plugin, input: text, language: config.inputLanguages.first, preferences: { SuggestionsShared.pluginPreferences(plugin) })
        for try await update in updates where update.isFinal {
            shown = update.result.versions.map(\.text).joined(separator: "\n")
        }
        let trimmed = shown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CommandTrial.Refusal(tr("没有结果", "No result", key: "pluginLibrary.noResult")) }
        return trimmed
    }
}

extension PluginShelf.Item {
    var runsAsYouType: Bool { type == .script && hosts.isEmpty }
    var isInstalled: Bool { state != .available && state != .unsupported }
}
