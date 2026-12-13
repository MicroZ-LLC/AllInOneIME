import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// A preset renamed to a plugin's name answers to its default name (`PresetCommand.name(in:custom:plugins:)`): the @ list
/// offers it so, and so do the hint and the request, which read the other preset written inside a preset's text by the
/// name it answers to.
@Suite(.serialized)
struct PresetNamePluginTests {
    /// @translate renamed "fix", and a plugin called "fix" installed: the list says `@translate`, the plugin `@fix`.
    private static let renamed = ["translate": PresetOverride(name: "fix")]
    private static let fix = InstalledPlugin(manifest: PluginManifest(name: "fix", version: "1.0.0", type: .script, script: "main.js"),
                                             directory: URL(fileURLWithPath: "/nonexistent/fix"), isLocal: true)

    /// The settings the session reads.
    final class Settings: @unchecked Sendable {
        var config: Config = .default
    }

    /// A session in English on the on-device model (`stub`), with `plugins` installed.
    private func host(_ presets: [String: PresetOverride], plugins: [InstalledPlugin], stub: StubAppleModel) -> FakeHost {
        let settings = Settings()
        settings.config.uiLanguage = "en"
        settings.config.provider = .apple
        settings.config.presetCommands = presets
        settings.config.outputLanguages = [.english, .chinese]
        let converter = Converter(loadConfig: { settings.config }, loadCredentials: { _ in throw AWSConfigError.profileNotFound("none") },
                                  loadKey: { _, _ in nil }, loadJargon: { _ in [] }, appleModel: stub)
        var services = SessionServices(loadSettings: { settings.config })
        services.levelOne = { .engine(FakeEngine()) }
        services.converter = converter
        services.plugins = { _ in plugins }
        let host = FakeHost(services: services, composer: Composer())
        host.focus()
        host.composer.setInputMode(.english)
        return host
    }

    /// "@improve @translate hello" typed.
    private func typeBoth(_ host: FakeHost) {
        host.press(FakeHost.at)
        host.type("improve")
        host.press(FakeHost.tab)
        host.type("@translate hello")
    }

    @Test func theListOffersTheRenamedPresetUnderItsDefaultName() {
        let commands = Command.catalog([], plugins: [Self.fix], presets: Self.renamed)
        #expect(Command.preset(.translate, in: commands)?.name == "translate")
        #expect(commands.contains { $0.name == "fix" && $0.plugin != nil })
    }

    /// The hint says what `@improve @translate` does with the plugin installed as without it.
    @Test func theHintReadsTheOtherPresetByTheNameTheListGivesIt() async {
        await withInterfaceLanguage("en") {
            let plain = host([:], plugins: [], stub: StubAppleModel(answer: ["x"]))
            let clash = host(Self.renamed, plugins: [Self.fix], stub: StubAppleModel(answer: ["x"]))
            for host in [plain, clash] { typeBoth(host) }
            #expect(clash.composer.draft == plain.composer.draft, "\(clash.composer.draft)")
            let expected = SessionText.draftHint(plain.composer, config: plain.session.services.loadSettings(), language: "en")
            let hint = SessionText.draftHint(clash.composer, config: clash.session.services.loadSettings(), language: "en")
            #expect(!hint.isEmpty && hint == expected, "\(hint) vs \(expected)")
        }
    }

    /// What is sent for `@improve @translate hello` with the plugin installed is what is sent without it: both presets
    /// on "hello", "@translate" not left in the text.
    @Test func theRequestReadsTheOtherPresetByTheNameTheListGivesIt() async throws {
        try await withInterfaceLanguage("en") {
            let plainModel = StubAppleModel(answer: ["x"]), clashModel = StubAppleModel(answer: ["x"])
            let plain = host([:], plugins: [], stub: plainModel)
            let clash = host(Self.renamed, plugins: [Self.fix], stub: clashModel)
            for host in [plain, clash] {
                typeBoth(host)
                host.press(FakeHost.enter)
                #expect(host.settle { host.composer.phase == .choosing }, "\(host.composer.phase)")
            }
            let sent = try #require(clashModel.requests.first), expected = try #require(plainModel.requests.first)
            #expect(!sent.prompt.contains("@translate"), "\(sent.prompt)")
            #expect(sent == expected)
            // The conversation's header names what it translates into, as without the plugin.
            let title = clash.panel?.chat?.title ?? ""
            #expect(!title.isEmpty && title == plain.panel?.chat?.title, "\(title) vs \(plain.panel?.chat?.title ?? "")")
            // Round 2 reads round 1's text the same way.
            for host in [plain, clash] {
                host.type("shorter")
                host.press(FakeHost.enter)
                #expect(host.settle { host.composer.chatRound == 2 && host.composer.phase == .choosing }, "\(host.composer.phase)")
            }
            #expect(clashModel.requests.count == 2 && clashModel.requests.last == plainModel.requests.last,
                    "\(clashModel.requests.last?.prompt ?? "") vs \(plainModel.requests.last?.prompt ?? "")")
        }
    }

    /// A preset renamed to the plugin's name and run on its own (`@translate hello`, `@improve hello`) is asked by the
    /// name the list gives it: the request is the one sent without the plugin, never naming `@fix`.
    @Test func aRenamedPresetRunAloneIsAskedByTheNameTheListGivesIt() async throws {
        try await withInterfaceLanguage("en") {
            for preset in PresetCommand.allCases {
                let plainModel = StubAppleModel(answer: ["x"]), clashModel = StubAppleModel(answer: ["x"])
                let plain = host([:], plugins: [], stub: plainModel)
                let clash = host([preset.rawValue: PresetOverride(name: "fix")], plugins: [Self.fix], stub: clashModel)
                for host in [plain, clash] {
                    host.press(FakeHost.at)
                    host.type(preset.defaultName)
                    host.press(FakeHost.tab)
                    host.type("hello")
                    host.press(FakeHost.enter)
                    #expect(host.settle { host.composer.phase == .choosing }, "\(preset): \(host.composer.phase)")
                }
                let sent = try #require(clashModel.requests.first), expected = try #require(plainModel.requests.first)
                #expect(!sent.instructions.contains("@fix"), "\(preset): \(sent.instructions)")
                #expect(sent == expected, "\(preset)")
            }
        }
    }
}
