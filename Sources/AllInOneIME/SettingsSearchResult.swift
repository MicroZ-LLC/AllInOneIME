import AllInOneIMECore
import Foundation

enum SettingsSearchResult: Equatable {
    case spot(SettingsSpot)
    case builtin(Command)

    var title: String {
        switch self {
        case let .spot(spot): return spot.title
        case let .builtin(command): return BuiltinRow.title(of: command)
        }
    }

    func place(_ config: Config, plugins: [String]) -> String {
        switch self {
        case let .spot(spot): return spot.destination.place
        case let .builtin(command):
            return SettingsPage.commands.title + " › " + config.commandTrigger + Self.name(of: command, config, plugins)
        }
    }

    static func search(_ query: String, config: Config, plugins: [String] = []) -> [SettingsSearchResult] {
        SettingsSpot.search(query, trigger: config.commandTrigger, config: config).map(Self.spot)
            + builtins(query, config: config, plugins: plugins).map(Self.builtin)
    }

    static func builtins(_ query: String, config: Config, plugins: [String] = []) -> [Command] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return [] }
        return Command.builtins.filter { command in
            let trigger = config.commandTrigger
            let text = [trigger + command.name, trigger + name(of: command, config, plugins), BuiltinRow.title(of: command)]
                .joined(separator: " ").lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }

    private static func name(of command: Command, _ config: Config, _ plugins: [String]) -> String {
        command.preset.map { config.preset($0, plugins: plugins).name } ?? command.name
    }
}
