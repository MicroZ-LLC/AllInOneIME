import AllInOneIMECore
import AppKit

@MainActor
enum ScriptMakerLive {
    struct Trip {
        var name: String
        var idea: ScriptIdea
        var change: String?
    }

    static let trips = [
        Trip(name: "meeting", idea: ScriptIdea(wish: "把口语时间写成正式的会议时间", typed: "2027年1月6日下午3点", wanted: "2027-01-06（周三）15:00–16:00"),
             change: "后面加上「北京时间」"),
        Trip(name: "split", idea: ScriptIdea(wish: "算 AA 制每人付多少，保留两位小数", typed: "358 4人", wanted: "每人 89.50 元"), change: "加上总价"),
        Trip(name: "bullets", idea: ScriptIdea(wish: "把用逗号或顿号隔开的内容变成编号列表", typed: "买菜、洗车，取快递", wanted: "1. 买菜\n2. 洗车\n3. 取快递")),
        Trip(name: "amount", idea: ScriptIdea(wish: "把数字金额写成中文大写", typed: "1024.5", wanted: "壹仟零贰拾肆元伍角")),
        Trip(name: "relative", idea: ScriptIdea(wish: "算离某一天还有几天", typed: "2027-02-06", wanted: "还有 39 天")),
        Trip(name: "rate", idea: ScriptIdea(wish: "按今天的汇率把美元换成人民币", typed: "100", wanted: "100 美元 ≈ 720.00 人民币")),
        Trip(name: "email", idea: ScriptIdea(wish: "帮我把这句话用邮件发给同事", typed: "明天开会", wanted: "已发送")),
    ]

    static func run(output: URL, chinese: Bool, only: String?, local: String?) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        UIText.choice = chinese ? "zh" : "en"
        let plugins = output.appendingPathComponent("plugins", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: plugins, withIntermediateDirectories: true)
            let config = try chosenConfig(local: local)
            print("provider: \(config.provider.displayName)")
            for trip in trips where only == nil || only == trip.name { walk(trip, config: config, plugins: plugins, output: output) }
        } catch {
            print("stopped: \(UIText.describe(error))")
            exit(1)
        }
        exit(0)
    }

    private static func chosenConfig(local: String?) throws -> Config {
        guard let local else { return try Config.load() }
        var config = Config.default
        config.provider = .openai
        config.openai = ProviderSettings(model: "claude", baseURL: local)
        config.timeoutSeconds = 120
        return config
    }

    private static func maker(_ config: Config) -> ScriptMaker {
        guard config.openai.model == "claude" else { return .live(config: config) }
        return .live(config: config, loadKey: { _, _ in "local" })
    }

    private static func walk(_ trip: Trip, config: Config, plugins: URL, output: URL) {
        print("== \(trip.name): \(trip.idea.wish) | \(trip.idea.typed) -> \(trip.idea.wanted)")
        let scripts = MadeScripts(directory: plugins)
        let model = ScriptMakerModel(provider: config.provider, maker: maker(config), taken: []) { draft, idea, _ in
            try scripts.install(draft, idea: idea)
        }
        (model.wish, model.typed, model.wanted) = (trip.idea.wish, trip.idea.typed, trip.idea.wanted)
        ask(model, step: "first", trip: trip, output: output)
        if let change = trip.change, case .ready = model.phase {
            model.change = change
            ask(model, step: "changed", trip: trip, output: output)
        }
        guard case .ready = model.phase else { return }
        var folder: String?
        model.install { folder = $0.directory.path }
        wait(for: model) { folder != nil }
        print("installed: \(folder ?? "no") \(model.problem ?? "")")
    }

    private static func ask(_ model: ScriptMakerModel, step: String, trip: Trip, output: URL) {
        let started = Date()
        model.ask()
        wait(for: model)
        report(model, started: started)
        picture(model, trip.name + "-" + step, output)
        for round in ["-allowed", "-allowed-again"] {
            guard case .network = model.phase else { return }
            model.allow()
            wait(for: model)
            report(model, started: started)
            picture(model, trip.name + "-" + step + round, output)
        }
    }

    private static func wait(for model: ScriptMakerModel, until done: () -> Bool = { false }) {
        let limit = Date().addingTimeInterval(180)
        while model.isWorking, !done(), Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }

    private static func report(_ model: ScriptMakerModel, started: Date) {
        let seconds = String(format: "%.1f s", Date().timeIntervalSince(started))
        switch model.phase {
        case let .ready(ready):
            print("ready in \(seconds), matches: \(ready.matches), @\(ready.draft.name), hosts: \(ready.draft.hosts)")
            for trial in [ready.example] + ready.others { print("  \(trial.typed) -> \(trial.result)") }
        case let .network(draft): print("asks for the network in \(seconds): \(draft.hosts)")
        case .asking, .working, .installing: print("not ready in \(seconds)")
        }
        if let problem = model.problem { print("problem: \(problem)") }
    }

    private static func picture(_ model: ScriptMakerModel, _ name: String, _ output: URL) {
        ScriptMakerImages.snapshot(model, false, output.appendingPathComponent(name + ".png"))
    }
}
