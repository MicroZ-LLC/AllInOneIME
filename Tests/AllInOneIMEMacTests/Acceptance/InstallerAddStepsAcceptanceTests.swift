import Foundation
import Testing

@Suite(.serialized)
struct InstallerAddStepsAcceptanceTests {
    @Test func freshInstallDialogKeepsTheStepsToAddTheInputSource() throws {
        for (lang, probe, markers) in [
            ("en", "Cancel", ["System Settings", "Keyboard", "Input Sources", "AllInOneIME"]),
            ("zh", "取消", ["系统设置", "键盘", "输入法", "AllInOneIME"]),
        ] {
            let child = try ReviewUI076InstallerChild.run(interface: lang)
            try #require(child["PROBE"] == probe)
            let text = try #require(child["ADD_IN_START"])
            for marker in markers {
                #expect(text.contains(marker), "dialog text must carry the steps (\(lang)): missing \"\(marker)\" in: \(text)")
            }
        }
    }

    @Test func guardsGetStartedMentionAndUpdateDialogSteps() throws {
        for (lang, button, system) in [("en", "Get Started", "System Settings"), ("zh", "开始使用", "系统设置")] {
            let child = try ReviewUI076InstallerChild.run(interface: lang)
            #expect(try #require(child["ADD_IN_START"]).contains(button))
            #expect(try #require(child["MANUAL_ADD_HINT"]).contains(system))
            #expect(child["ARGS_FRESH"] == "--start")
            #expect(child["ARGS_UPDATE"] == "")
        }
    }
}
