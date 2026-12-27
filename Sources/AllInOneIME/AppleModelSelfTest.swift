import AllInOneIMECore
import AppKit

extension SelfTest {
    static func testAppleModel(_ controller: AllInOneIMEInputController, _ client: FakeTextClient, snapshotDirectory: URL) {
        let availability = AppleModel.system.availability
        section("Apple Intelligence on this Mac (\(availability.rawValue))")
        guard availability == .available else {
            return skip("Apple Intelligence on this Mac", noOnDeviceModel)
        }
        needing(.composing)
        let (converterBefore, settingsBefore) = (controller.services.converter, settings)
        defer {
            (controller.services.converter, settings) = (converterBefore, settingsBefore)
            controller.applySettings()
        }
        var apple = settings
        apple.provider = .apple
        apple.setOrder([OutputLanguage.english, .chinese])
        apple.rewriteStyles = ["简洁"]
        settings = apple
        let fixed = apple
        controller.services.converter = Converter(loadConfig: { fixed })
        controller.applySettings()

        tapShift(controller, client)
        let sentence = "i think we should moved the meeting to next week"
        check(improve(controller, client), "@improve drafted")
        type(sentence, controller, client)
        check(act(controller, client), "the action key sends it to the on-device model")
        if finishConversion(controller, "Apple Intelligence @improve (English)") {
            let choices = controller.composer.choices
            let versions = choices.filter { $0.kind == .version }
            check(
                versions.count == 3 && versions.allSatisfy { !$0.text.containsHan && $0.text.wordingKey != sentence.wordingKey },
                "3 polished English versions in the line-tagged format")
            check(choices.contains { $0.kind == .rewrite("简洁") && !$0.text.containsHan }, "the concise rewrite, in English")
        }
        _ = escape(controller, client)
        _ = escape(controller, client)
        controller.commitComposition(client)
        tapShift(controller, client)

        check(improve(controller, client), "@improve drafted (pinyin)")
        type("mingtiankaihuiwokenengyaochidao", controller, client)
        _ = enter(controller, client)
        if finishConversion(controller, "Apple Intelligence @improve (Chinese)") {
            let versions = controller.composer.choices.filter { $0.kind == .version }
            check(
                (2...3).contains(versions.count) && versions.allSatisfy(\.text.containsHan),
                "Chinese versions (\(versions.count) shown)")
        }
        _ = escape(controller, client)
        _ = escape(controller, client)
        controller.commitComposition(client)

        needing([])
        let pickedBefore = UIText.choice
        defer { UIText.choice = pickedBefore }
        for chinese in [true, false] {
            UIText.choice = chinese ? "zh" : "en"
            let preview = SettingsModel(configURL: Config.defaultURL, persists: false)
            preview.config.provider = .apple
            preview.config.setOrder([OutputLanguage.english])
            preview.config.uiLanguage = chinese ? "zh" : "en"
            preview.runTest()
            _ = pump(timeout: 30) { preview.testStatus != .running }
            if case let .passed(text) = preview.testStatus {
                check(true, "Test Connection with Apple Intelligence: \(text.replacingOccurrences(of: "\n", with: " / "))")
            } else {
                check(false, "Test Connection with Apple Intelligence failed: \(preview.testStatus)")
            }
            SettingsImage.render(
                preview, page: .ai,
                to: snapshotDirectory.appendingPathComponent(chinese ? "apple-settings.png" : "apple-settings-en.png")
            ) { seconds in
                _ = pump(timeout: seconds) { false }
            }
        }
    }
}
