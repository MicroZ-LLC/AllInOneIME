import Foundation
import Testing
@testable import AllInOneIMECore

/// Settings → AI → AI commands, the Mac's list (`AICommandRow`; 0.7.8 review of the Mac's sources), each finding
/// reproduced as a test before it was fixed: a prompt command's Save refuses a name another command has (a built-in's, a
/// plugin's, a preset's new one) as the command editor's does; a preset's Save refuses a name it wouldn't answer to; a
/// prompt command's Delete asks first and deletes the command its row shows.
@Suite(.serialized)
struct AICommandsListReviewTests {
    private func file(_ json: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ai-commands-list-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("config.json")
        try Data(json.utf8).write(to: url)
        return url
    }

    private func prompt(_ name: String) -> CustomCommand {
        CustomCommand(name: name, type: .prompt, prompt: "Sum up the week.")
    }

    // MARK: 1. A name another command has

    /// A built-in's name (`question`, a preset's default), a plugin's, another prompt command's, and the name a preset was
    /// renamed to are refused, as the command editor refuses them (`CustomCommand.problem(among:)`, `.nameTaken`). Every
    /// name the list does save is offered under it, and no preset loses its new name to it.
    @Test func aPromptCommandCantTakeAnotherCommandsName() throws {
        let json = #"{"presetCommands":{"improve":{"name":"fix"}},"customCommands":[{"name":"weekly","type":"prompt","prompt":"Sum up."}]}"#
        let config = try Config.load(from: try file(json))
        #expect(config.presetName(.improve) == "fix")
        for name in ["question", "translate", "improve", "jira", "fix", "Weekly"] {
            #expect(config.aiCommandProblem(prompt(name), editing: nil, plugins: ["jira"]) == .nameTaken, "\(name)")
        }
        #expect(config.aiCommandProblem(prompt("weekly"), editing: "weekly", plugins: ["jira"]) == nil, "its own name")
        #expect(config.aiCommandProblem(prompt("standup"), editing: nil, plugins: ["jira"]) == nil)
        #expect(config.aiCommandProblem(CustomCommand(name: "standup", type: .prompt, prompt: " "), editing: nil) == .emptyPrompt)
        #expect(config.aiCommandProblem(prompt("fix me"), editing: nil) == .nameNotLetters)

        for name in ["question", "translate", "fix", "standup"] where config.aiCommandProblem(prompt(name), editing: nil) == nil {
            let url = try file(json)
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            #expect(SettingsStore(configURL: url).saveCommand(prompt(name), editing: nil))
            let saved = try Config.load(from: url)
            let catalog = Command.catalog(saved.customCommands, presets: saved.presetCommands)
            #expect(catalog.contains { $0.name == name && $0.preset == nil && $0.custom?.type == .prompt },
                    "@\(name) is saved and listed, but typing it runs another command")
            #expect(saved.presetName(.improve) == "fix", "@\(name) is saved, and @improve silently goes back to improve")
        }
    }

    /// A preset renamed to a name it wouldn't answer to (`PresetCommand.name(in:custom:plugins:)`: a built-in's, the other
    /// preset's, a plugin's, a custom command's, not letters only) is refused, and nothing is saved; none typed or its
    /// default name is its default again. Every name the list does save is the name it answers to.
    @Test func aPresetCantBeRenamedToANameItWouldNotAnswerTo() throws {
        let json = #"{"presetCommands":{"translate":{"name":"fanyi"}},"customCommands":[{"name":"weekly","type":"prompt","prompt":"Sum up."}]}"#
        let config = try Config.load(from: try file(json))
        let refused: [(String, CustomCommand.Problem)] = [
            ("translate", .nameTaken), ("question", .nameTaken), ("fanyi", .nameTaken), ("weekly", .nameTaken), ("jira", .nameTaken),
            ("改进", .nameNotLetters), ("fix me", .nameNotLetters), (String(repeating: "a", count: 25), .nameNotLetters),
        ]
        for (name, problem) in refused {
            #expect(config.presetNameProblem(.improve, name, plugins: ["jira"]) == problem, "\(name)")
        }
        for name in ["polish", " Polish ", "", "improve", "IMPROVE"] {
            #expect(config.presetNameProblem(.improve, name, plugins: ["jira"]) == nil, "\(name)")
        }

        for name in ["translate", "fanyi", "weekly", "改进", "fix me", "polish", ""] where config.presetNameProblem(.improve, name) == nil {
            let url = try file(json)
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            SettingsStore(configURL: url).savePreset(.improve, name: name, summary: "", prompt: "")
            let typed = name.trimmingCharacters(in: .whitespaces).lowercased()
            #expect(try Config.load(from: url).preset(.improve).name == (typed.isEmpty ? "improve" : typed),
                    "\"\(name)\" is saved, but the list still shows @improve")
        }
    }

    // MARK: 2. Delete

    /// A prompt command deleted is gone for good (with iCloud Sync, from every Mac): its Delete asks first, as the
    /// Commands page's did in 0.7.7; a preset's doesn't (it stays in the list with Add Back). Confirmed, the command the
    /// row shows goes, not another of its name (a run command before it, as a config edited by hand can have).
    @Test func aPromptCommandsDeleteAsksFirstAndDeletesTheCommandItsRowShows() throws {
        let url = try file(#"{"customCommands":[{"name":"weekly","type":"run","argv":["/usr/bin/true"]},{"name":"weekly","type":"prompt","prompt":"Sum up the week."}]}"#)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = SettingsStore(configURL: url)
        let rows = store.config.aiCommandRows(language: "en")
        #expect(rows.map(\.id) == ["preset:improve", "preset:translate", "weekly"])
        #expect(rows.filter { $0.preset != nil }.allSatisfy { !$0.deleteAsksFirst })
        let row = try #require(rows.last)
        #expect(row.deleteAsksFirst, "your own prompt command is deleted at once, and nothing brings it back")

        store.deleteCommand(named: row.id, shown: row.command)
        let left = try Config.load(from: url).customCommands
        #expect(left.map(\.type) == [.run], "the run command of the same name was deleted instead: \(left)")
    }
}
