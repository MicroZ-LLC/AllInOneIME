@testable import AllInOneIMEMac
import Foundation
import Testing

struct Freeze362FocusedFieldTests {
    typealias Source = FollowUpFront078Source

    static let own: pid_t = 4242, other: pid_t = 777, launcher: pid_t = 888

    final class World: @unchecked Sendable {
        var focused: [pid_t?]
        var asked: [pid_t] = []
        var flipAfterAsk: pid_t?
        init(_ focused: [pid_t?]) { self.focused = focused }

        func tell() -> pid_t? { focused.count > 1 ? focused.removeFirst() : focused.first ?? nil }
    }

    @Test func aReadWhoseAnswerFlipsToOurOwnProcessBetweenTheCheckAndTheAskReachesNoOwnProcess() {
        let world = World([Self.other, Self.own])
        let element: String? = FocusedElementRead.read(ownPID: Self.own, focusedApplication: world.tell) { pid in
            world.asked.append(pid)
            return "element of \(pid)"
        }
        #expect(!world.asked.contains(Self.own), "an Accessibility ask reached our own process: \(world.asked)")
        #expect(element == nil || element == "element of \(Self.other)", "\(String(describing: element))")
    }

    @Test func aReadWhoseFocusedApplicationIsOurOwnIsRefusedAndAsksNothing() {
        let world = World([Self.own])
        let element: String? = FocusedElementRead.read(ownPID: Self.own, focusedApplication: world.tell) { pid in
            world.asked.append(pid)
            return "element of \(pid)"
        }
        #expect(world.asked.isEmpty, "asked \(world.asked) though our own application is the focused one")
        #expect(element == nil)
    }

    @Test func aReadWithNoFocusedApplicationAsksNothing() {
        let world = World([nil])
        let element: String? = FocusedElementRead.read(ownPID: Self.own, focusedApplication: world.tell) { world.asked.append($0); return "x" }
        #expect(world.asked.isEmpty && element == nil)
    }

    @Test(arguments: [Freeze362FocusedFieldTests.other, Freeze362FocusedFieldTests.launcher])
    func aReadOfAnotherProcessesFieldProceeds(pid: pid_t) {
        let world = World([pid])
        let element: String? = FocusedElementRead.read(ownPID: Self.own, focusedApplication: world.tell) { asked in
            world.asked.append(asked)
            return "element of \(asked)"
        }
        #expect(world.asked == [pid], "\(world.asked)")
        #expect(element == "element of \(pid)")
    }

    @Test func aReadWhoseAskTellsNothingTellsNothing() {
        let element: String? = FocusedElementRead.read(ownPID: Self.own, focusedApplication: { Self.other }) { _ in nil }
        #expect(element == nil)
    }

    @Test func theExecutableNeverAsksTheSystemWideElementForTheFocusedElement() throws {
        let file = "\(Source.executable)/FocusedField.swift"
        let functions = try Source.functions(in: file)
        let readers = functions.filter { $0.name == "element" && !$0.whole.contains("chromium: Bool") }
        #expect(!readers.isEmpty && readers.allSatisfy { $0.body.contains("FocusedElementRead.read(") },
                "element()/element(in:) don't decide by FocusedElementRead.read: \(readers.map(\.whole))")
        for function in functions where function.body.contains("AXUIElementCreateSystemWide") {
            #expect(function.body.contains("kAXFocusedApplicationAttribute"),
                    "\(function.name) uses the system-wide element for something but the focused application")
            #expect(!function.body.contains("kAXFocusedUIElementAttribute") && !Source.calls("focusedElement", in: function.body),
                    "\(function.name) asks the system-wide element for the focused element: \(function.body)")
        }
    }
}
