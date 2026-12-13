import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Settings → AI → AI commands, the Mac's list (`AICommandRow`; 0.7.8 review of the Mac's sources), each finding
/// reproduced as a test before it was fixed: a prompt command's Save refuses a name another command has (a built-in's, a
/// plugin's, a preset's new one) as the command editor's does; a preset's Save refuses a name it wouldn't answer to; a
/// prompt command's Delete asks first and deletes the command its row shows. Then the review of that fix (PR #304): a
/// Save edits the command its row shows, is checked against the settings as they are now and names it in lowercase; a
/// preset's row shows the name it answers to; the settings document saves and deletes as the Mac's list does.
@Suite(.serialized)
struct AICommandsListReviewTests {
    private func file(_ json: String) throws -> URL {
        let folder = TestScratch.temporary("ai-commands-list-\(UUID().uuidString)")  // removed as the tests end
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

    // MARK: 3. The review of this fix (PR #304)

    /// The plugins folder next to the config file at `url`, with a plugin `name` installed in it.
    private func pluginsFolder(next url: URL, with name: String) throws -> URL {
        let plugins = url.deletingLastPathComponent().appendingPathComponent("plugins", isDirectory: true)
        let folder = plugins.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"name":"\#(name)","version":"1.0.0","api":1,"type":"prompt","prompt":"Sum up the issue."}"#.utf8)
            .write(to: folder.appendingPathComponent("plugin.json"))
        return plugins
    }

    /// `config.json` written as another Mac's sync writes it while the list is open, dated later than the store read it.
    private func writtenMeanwhile(_ json: String, to url: URL) throws {
        try Data(json.utf8).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: url.path)
    }

    /// The Save of a prompt command edits the command its row shows, not another of its name (a run command before it,
    /// as a config edited by hand can have): edited or renamed, the run command stays, and what the form doesn't show
    /// (its icon) is kept.
    @Test func aPromptCommandsSaveEditsTheCommandItsRowShows() throws {
        let url = try file(#"{"customCommands":[{"name":"weekly","type":"run","argv":["/usr/bin/true"]},{"name":"weekly","type":"prompt","prompt":"Sum up the week.","icon":"star"}]}"#)
        let store = SettingsStore(configURL: url)
        let row = try #require(store.config.aiCommandRows(language: "en").last)
        #expect(store.saveAICommand(row, name: "weekly", summary: "", prompt: "Sum up the week, briefly.") == nil)
        var saved = try Config.load(from: url).customCommands
        #expect(saved.map(\.type) == [.run, .prompt], "the run command of the same name was overwritten: \(saved)")
        #expect(saved.last?.prompt == "Sum up the week, briefly." && saved.last?.icon == "star", "\(saved)")

        let edited = try #require(store.config.aiCommandRows(language: "en").last)
        #expect(store.saveAICommand(edited, name: "standup", summary: "", prompt: "Stand up.") == nil)
        saved = try Config.load(from: url).customCommands
        #expect(saved.map(\.name) == ["weekly", "standup"] && saved.map(\.type) == [.run, .prompt], "\(saved)")
    }

    /// The core's settings document (`ai.commands`, Windows' Settings and any other client) saves and deletes as the
    /// Mac's list does (rule 1): a name another command has, or a preset's name it wouldn't answer to, is refused with
    /// nothing saved; a prompt command's Save and Delete are the command its row shows; a name is saved in lowercase.
    @Test func theSettingsDocumentsAICommandsSaveAndDeleteAsTheMacsListDoes() throws {
        let url = try file(#"{"presetCommands":{"improve":{"name":"fix"}},"customCommands":[{"name":"weekly","type":"run","argv":["/usr/bin/true"]},{"name":"weekly","type":"prompt","prompt":"Sum up the week."}]}"#)
        let service = SettingsService(store: SettingsStore(configURL: url), platform: .windows,
                                      library: PluginLibrary(directory: try pluginsFolder(next: url, with: "jira")))
        func act(_ name: String, _ item: String?, _ fields: [String: String] = [:]) -> SettingsProblem? {
            let value: AIConfig.JSONValue? = fields.isEmpty ? nil : .object(fields.mapValues { .string($0) })
            let done = service.performNow(SettingsAction(field: SettingsSchema.aiCommandsField, name: name, item: item, value: value))
            if case let .failure(problem) = done { return problem }
            return nil
        }
        for name in ["question", "fix", "jira", "improve"] {
            #expect(act(SettingsAction.add, nil, ["name": name, "prompt": "Sum up."])?.code == .badValue, "@\(name) was saved")
        }
        for name in ["translate", "jira", "weekly", "改进", "fix me"] {
            #expect(act(SettingsAction.save, "preset:improve", ["name": name, "prompt": "Make it better."])?.code == .badValue,
                    "@improve was renamed \(name), a name it doesn't answer to")
        }
        var config = try Config.load(from: url)
        #expect(config.presetCommands["improve"]?.name == "fix" && config.presetName(.improve) == "fix", "\(config.presetCommands)")
        #expect(config.customCommands.map(\.name) == ["weekly", "weekly"], "\(config.customCommands)")

        #expect(act(SettingsAction.add, nil, ["name": " Standup ", "prompt": "Stand up."]) == nil)
        #expect(act(SettingsAction.save, "weekly", ["name": "weekly", "prompt": "Sum up the week, briefly."]) == nil)
        config = try Config.load(from: url)
        #expect(config.customCommands.map(\.name) == ["weekly", "weekly", "standup"], "\(config.customCommands)")
        #expect(config.customCommands.map(\.type) == [.run, .prompt, .prompt], "\(config.customCommands)")
        #expect(config.customCommands[1].prompt == "Sum up the week, briefly.")

        #expect(act(SettingsAction.delete, "weekly") == nil)
        config = try Config.load(from: url)
        #expect(config.customCommands.map(\.type) == [.run, .prompt], "the run command was deleted instead: \(config.customCommands)")
    }

    /// A preset renamed to a plugin's name (one installed after, or synced from a Mac without it) answers to its default
    /// name (`Command.catalog`), and its row says so, in the Mac's list and in the settings document: its Save, the name
    /// as shown, goes through.
    @Test func aPresetsRowShowsTheNameItAnswersTo() throws {
        let url = try file(#"{"presetCommands":{"improve":{"name":"jira"}}}"#)
        let plugins = try pluginsFolder(next: url, with: "jira")
        let installed = PluginStore.load(from: plugins).plugins
        #expect(installed.map(\.name) == ["jira"])
        let store = SettingsStore(configURL: url)
        let catalog = Command.catalog(store.config.customCommands, plugins: installed, presets: store.config.presetCommands)
        #expect(Command.preset(.improve, in: catalog)?.name == "improve")

        let row = try #require(store.config.aiCommandRows(language: "en", plugins: ["jira"]).first)
        #expect(row.name == "improve", "the list shows @\(row.name); typing it runs the plugin")
        #expect(store.saveAICommand(row, name: row.name, summary: row.summary, prompt: "Make it better.", plugins: ["jira"]) == nil,
                "the Save of the name the row shows is refused")

        let service = SettingsService(store: store, platform: .windows, library: PluginLibrary(directory: plugins))
        let item = try #require(service.document().field(SettingsSchema.aiCommandsField)?.items?.first)
        #expect(item.title == "@improve", "the settings document shows \(item.title); typing it runs the plugin")
    }

    /// Save is checked against the settings as they are when it is pressed, not as the list read them: a name another
    /// Mac gave a preset meanwhile (iCloud Sync), or a command took meanwhile, is refused, and the preset keeps its name.
    @Test func aSaveIsCheckedAgainstTheSettingsAsTheyAreNow() throws {
        let url = try file(#"{"customCommands":[]}"#)
        let store = SettingsStore(configURL: url)
        let translate = try #require(store.config.aiCommandRows(language: "en").first { $0.preset?.preset == .translate })

        try writtenMeanwhile(#"{"presetCommands":{"improve":{"name":"fix"}},"customCommands":[]}"#, to: url)
        #expect(store.saveAICommand(nil, name: "fix", summary: "", prompt: "Fix it.") == .nameTaken)
        var saved = try Config.load(from: url)
        #expect(saved.presetName(.improve) == "fix" && saved.customCommands.isEmpty, "@fix was saved, and @improve lost its name")

        try writtenMeanwhile(#"{"presetCommands":{"improve":{"name":"fix"}},"customCommands":[{"name":"polish","type":"prompt","prompt":"Polish."}]}"#, to: url)
        #expect(store.saveAICommand(translate, name: "polish", summary: "", prompt: "") == .nameTaken)
        saved = try Config.load(from: url)
        #expect(saved.presetCommands["translate"]?.name == nil, "@translate was renamed polish, a name it doesn't answer to")
    }

    /// A prompt command's name is saved in lowercase, as the command editor and a preset's Save save theirs: typed
    /// "Weekly", it is @weekly.
    @Test func aPromptCommandsNameIsSavedInLowercase() throws {
        let url = try file(#"{"customCommands":[]}"#)
        let store = SettingsStore(configURL: url)
        #expect(store.saveAICommand(nil, name: " Weekly ", summary: "", prompt: "Sum up the week.") == nil)
        #expect(try Config.load(from: url).customCommands.map(\.name) == ["weekly"])
    }
}
