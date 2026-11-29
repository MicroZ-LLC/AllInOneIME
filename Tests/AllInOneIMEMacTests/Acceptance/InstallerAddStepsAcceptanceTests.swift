import Foundation
import Testing

// Spec (0.7.6 review, item 6): after a fresh install whose input source macOS left to the user to add, the installer's
// last dialog has two buttons, Get Started (opens the guide) and Done (just quits). A user who clicks Done never sees
// the guide, so the dialog's own text must keep the steps to add the input source (as the update dialog's
// `manualAddHint` does): where in System Settings, and what to pick. Pointing at "Get Started" alone isn't enough.
//
// Driven through the installer child compiled by ReviewUI076InstallerChild (it prints `Installer.addInStart`, the
// dialog text for that state, and `manualAddHint`, the update dialog's steps).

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

    /// Must stay: the dialog still points at Get Started, and the update dialog's steps stay as they are.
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
