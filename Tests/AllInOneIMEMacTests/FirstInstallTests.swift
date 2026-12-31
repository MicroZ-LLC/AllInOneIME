import Foundation
import Testing

struct FirstInstallTests {
    let source = StartAndAutocompleteWiringTests()

    @Test func theStartComesInFrontOfTheOtherAppsWindows() throws {
        let window = try source.code("Sources/AllInOneIME/StartWindow.swift")
        let front = try source.block(window, "private static func bringToFront(")
        #expect(front.contains("orderFrontRegardless()"), "macOS leaves it behind Finder's window: \(front)")
        let show = try source.block(window, "static func show()")
        #expect(show.components(separatedBy: "bringToFront(window)").count == 3, "a way to show it that leaves it behind: \(show)")
        #expect(!show.contains("makeKeyAndOrderFront"), "\(show)")
    }

    @Test func theStartComesBackOnceTheInputSourceIsAdded() throws {
        let window = try source.code("Sources/AllInOneIME/StartWindow.swift")
        let show = try source.block(window, "static func show()")
        #expect(show.contains("model.inputSourcesChanged(added: sourceAdded(), switchTo: { comeBackSwitched(model) })"), "\(show)")
        let back = try source.block(window, "private static func comeBackSwitched(")
        #expect(back.contains("comeBack()") && back.contains("switchToOurs(for: model)"), "\(back)")
        let tries = try source.block(window, "static func switchToOurs(")
        #expect(tries.contains("model.step == 1"), "tries again after the user moved on or chose another: \(tries)")
    }

    @Test func theStartComesBackOnceAccessibilityIsAllowed() throws {
        let card = try source.code("Sources/AllInOneIME/StartPermissionsCard.swift")
        let refresh = try source.block(card, "private func refresh()")
        #expect(refresh.contains("StartWindow.comeBack()"), "\(refresh)")
    }

    @Test func ourInputSourceIsSwitchedToOnceWhenItIsAddedOnStepOne() throws {
        let report = try Review076SecondPassChild.run("start-source-added")
        #expect(report["addedBefore"] == "0", "switched with nothing added: \(report)")
        #expect(report["anotherAdded"] == "0", "switched when another input source was added: \(report)")
        #expect(report["oursAdded"] == "1" && report["toldTwice"] == "1", "\(report)")
        #expect(report["pastStepOne"] == "1", "switched behind the user's back past step 1: \(report)")
    }

    @Test func theInstallerDoesNotSayItAddsTheInputSource() throws {
        let installer = try source.code("Sources/AllInOneIMEInstaller/main.swift")
        #expect(!installer.contains("AllInOneIME is added to your input sources"), "only the user can add one")
        #expect(!installer.contains("把 AllInOneIME 加进你的输入法列表"), "only the user can add one")
    }
}
