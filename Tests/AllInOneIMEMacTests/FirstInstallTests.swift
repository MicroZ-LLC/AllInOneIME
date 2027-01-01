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
        let look = try source.block(window, "static func lookForOurs(")
        #expect(look.contains("if sourceAdded() { model.inputSourcesChanged(added: true) { comeBackSwitched(model) } }"), "\(look)")
        let add = try source.block(source.code("Sources/AllInOneIME/StartView.swift"), "private var addStep: some View")
        #expect(add.contains("StartWindow.lookForOurs(model)"), "stays on step 1 when macOS doesn't tell it was added: \(add)")
        let back = try source.block(window, "private static func comeBackSwitched(")
        #expect(back.contains("comeBack()") && back.contains("switchToOurs(for: model)"), "\(back)")
        let again = try source.block(window, "static func comeBack()")
        #expect(again.contains("if SystemSettings.covers(window) || look < 3 && !NSApp.isActive { bringToFront(window) }"), "System Settings covers it again: \(again)")
        let tries = try source.block(window, "static func switchToOurs(")
        #expect(tries.contains("model.step == 1"), "tries again after the user moved on or chose another: \(tries)")
    }

    @Test func macOS273sStepsAreOnThePermissionsStepWhileAccessibilityIsNotAllowed() throws {
        let pane = try source.code("Sources/AllInOneIME/AccessibilityPane.swift")
        #expect(pane.contains("#available(macOS 27.3, *)"))
        for words in ["Override System Protections", "覆盖系统保护", "Recently Requested", "最近请求", "just click Continue"] {
            #expect(pane.contains(words), "a step or a name macOS shows is missing: \(words)")
        }
        let card = try source.code("Sources/AllInOneIME/StartPermissionsCard.swift")
        let body = try source.block(card, "var body: some View")
        #expect(body.contains("status != .granted, let allowing = AccessibilityPane.allowing(itemByItem: itemByItem)"), "\(body)")
    }

    @Test func allowOpensItsPageWhileTheInputSourcesListIsStillOpen() throws {
        let report = try Review076SecondPassChild.run("start-settings-sheet")
        #expect(report["listOpen"] == "true" && report["listOpenOn15"] == "true", "System Settings stays on the list: \(report)")
        #expect(report["listClosed"] == "false", "System Settings is quit for nothing: \(report)")
        #expect(report["startBehind"] == "true" && report["startInFront"] == "false", "\(report)")
        let settings = try source.code("Sources/AllInOneIME/SystemSettings.swift")
        #expect(try source.block(settings, "static func open(").contains("running.terminate()"))
        let card = try source.code("Sources/AllInOneIME/StartPermissionsCard.swift")
        let prompt = try source.block(card, "static func promptForAccessibility(afresh")
        #expect(prompt.contains("StartWindow.stayBehindSettings()") && prompt.contains("SystemSettings.open(") && prompt.contains("AccessibilityStepsPanel.show()"), "\(prompt)")
    }

    @Test func everyStepFitsTheWindowWithMacOS273sSteps() throws {
        let report = try Review076SecondPassChild.run("start-fits")
        let room = try #require(report["room"].flatMap { Int($0) })
        let languages = try #require(report["languages"]?.split(separator: " ").map(String.init))
        #expect(languages.count >= 9, "\(languages)")
        for language in languages {
            let heights = (report[language] ?? "").split(separator: " ").compactMap { Int($0) }
            #expect(heights.count == 4 && heights.allSatisfy { $0 <= room }, "\(language): a step's last row is out of the window: \(heights) of \(room)")
        }
        #expect(languages.allSatisfy { (report["\($0).card"].flatMap { Int($0) } ?? .max) <= room }, "\(report)")
    }

    @Test func theStartComesBackOnceAccessibilityIsAllowed() throws {
        let card = try source.code("Sources/AllInOneIME/StartPermissionsCard.swift")
        let refresh = try source.block(card, "private func refresh()")
        #expect(refresh.contains("StartWindow.comeBack()"), "\(refresh)")
    }

    @Test func ourInputSourceIsTakenBackAfterThePasswordThatAllowsAccessibility() throws {
        let report = try Review076SecondPassChild.run("start-after-password")
        #expect(report["leftOnUS"] == "true", "nihao types letters: \(report)")
        #expect(report["passwordAsked"] == "false" && report["ours"] == "false", "\(report)")
        let card = try source.code("Sources/AllInOneIME/StartPermissionsCard.swift")
        #expect(try source.block(card, "static func promptForAccessibility(afresh").contains("InputSourceAfterPassword.keepOurs()"))
    }

    @Test func ourInputSourceIsSwitchedToOnceWhenItIsAddedOnStepOne() throws {
        let report = try Review076SecondPassChild.run("start-source-added")
        #expect(report["addedBefore"] == "0", "switched with nothing added: \(report)")
        #expect(report["anotherAdded"] == "0", "switched when another input source was added: \(report)")
        #expect(report["oursAdded"] == "1" && report["toldTwice"] == "1", "\(report)")
        #expect(report["pastStepOne"] == "1", "switched behind the user's back past step 1: \(report)")
    }

    @Test func aMacWithoutAKnownWayToTypeChineseIsAskedBeforeTheSteps() throws {
        let report = try Review076SecondPassChild.run("start-chinese-question")
        #expect(report["knownWay"] == "none", "asked what the Mac already tells: \(report)")
        #expect(report["offered"] == "full/simplified", "\(report)")
        let english = try #require(report["english"]?.split(separator: " ").map(String.init))
        #expect(english.first == "full/simplified" && english.count == 5, "an English Mac isn't asked: \(report)")
        let hongKong = try #require(report["englishThenHongKong"]?.split(separator: " ").map(String.init))
        #expect(hongKong.first == "full/hongkong" && hongKong.count == 5, "\(report)")
        let view = try source.code("Sources/AllInOneIME/StartView.swift")
        let body = try source.block(view, "var body: some View")
        #expect(body.contains("if let choices = chinese.question"), "the steps can be finished with no way chosen: \(body)")
    }

    @Test func theStartComesBackOnceRemindersIsAnswered() throws {
        let services = try source.code("Sources/AllInOneIME/SessionServices+Mac.swift")
        #expect(services.contains("StartWindow.backInFront(ifAsked: RemindersBridge.asksFirst) { _ = try await RemindersBridge.add(draft) }"),
                "System Settings covers it after the answer")
        let back = try source.block(try source.code("Sources/AllInOneIME/StartWindow.swift"), "nonisolated static func backInFront(")
        #expect(back.contains("guard asks, await isKey else") && back.contains("await comeBackToStay()"), "\(back)")
    }

    @Test func settingsAndTheInstallerKnowAnInputSourceAddedInSystemSettings() throws {
        for path in ["AllInOneIME/InputSourceRegistrar.swift", "AllInOneIMEInstaller/Installer.swift",
                     "AllInOneIMEMac/IdentityFinish.swift"] {
            #expect(try source.code("Sources/" + path).contains("or: InputSourceList.thirdParty())"), "\(path)")
        }
    }

    @Test func updatesAreNotSpokenOfWhileTheStartIsOpen() throws {
        let updates = try source.code("Sources/AllInOneIME/Updates+Automatic.swift")
        #expect(try source.block(updates, "func automaticNotice()").contains("!StartWindow.isOpen"), "the list grows over Done")
    }

    @Test func theListUnderTheFieldLeavesTheExamplesInSight() throws {
        let step = try source.block(try source.code("Sources/AllInOneIME/StartView.swift"), "private var tryStep: some View")
        let examples = try #require(step.range(of: "StartModel.examples")), field = try #require(step.range(of: "TextField("))
        #expect(examples.lowerBound < field.lowerBound, "the list opens over the examples: \(step)")
    }

    @Test func aNewInstallEndsOnlyInGetStarted() throws {
        let installer = try source.code("Sources/AllInOneIMEInstaller/main.swift")
        #expect(try source.block(installer, "func installed()").contains("canSkip: !fresh"), "Done leaves the input method never started")
        #expect(try source.block(installer, "func finish(").contains("if button == nil || canSkip"))
    }

    @Test func theInstallerDoesNotSayItAddsTheInputSource() throws {
        let installer = try source.code("Sources/AllInOneIMEInstaller/main.swift")
        #expect(!installer.contains("AllInOneIME is added to your input sources"), "only the user can add one")
        #expect(!installer.contains("把 AllInOneIME 加进你的输入法列表"), "only the user can add one")
    }
}
