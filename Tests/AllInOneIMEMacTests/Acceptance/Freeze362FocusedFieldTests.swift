@testable import AllInOneIMEMac
import Foundation
import Testing

// Issue #362 (0.7.7), decision (b): close the `ownAppInFront` race. `FocusedField.element()` (the executable,
// Sources/AllInOneIME/FocusedField.swift) checks `ownAppInFront` and then sends the system-wide focused-element query.
// `ownWindowKey` is only set on the main thread from didBecomeKey, so a background read that starts as one of our panels
// becomes key still sends a query that runs in OUR process, off the main thread, inside SwiftUI's view graph: what #309
// (f8bdc290) tried to forbid. Wanted: no Accessibility read is ever sent to our own process from a background thread,
// refused by pid at the single reader: the focused APPLICATION's pid is read first (the system-wide focused-application
// attribute, which is not answered by the app asked about), our pid is refused, and the focused element is asked of that
// application's own element, never of the system-wide one.
//
// The seam the implementer must build, in the Mac library (Sources/AllInOneIMEMac, public, any thread, no AppKit):
//
//     public enum FocusedElementRead {
//         /// Asks `ask` for the focused element of the application `focusedApplication()` tells, and returns its answer;
//         /// asks nothing (nil) where no application is told or it is `ownPID`. `focusedApplication` is called as the read
//         /// is made (at the latest just before `ask`), never cached from an earlier check.
//         public static func read<Element>(ownPID: pid_t, focusedApplication: () -> pid_t?,
//                                          ask: (pid_t) -> Element?) -> Element?
//     }
//
// and FocusedField's `element()` and `element(in:)` must reach `focusedElement(of:)` only through it (source-read below):
// the product's `focusedApplication` reads the system-wide element's `kAXFocusedApplicationAttribute` and its pid, and
// `ask` is `focusedElement(of: AXUIElementCreateApplication(pid))`. A nonactivating panel of another process (a launcher)
// is the focused application then, so its field is still read.
struct Freeze362FocusedFieldTests {
    typealias Source = FollowUpFront078Source

    static let own: pid_t = 4242, other: pid_t = 777, launcher: pid_t = 888

    /// What the fake world tells, changing as the reader asks (a panel of ours becomes key during the read).
    final class World: @unchecked Sendable {
        var focused: [pid_t?]
        var asked: [pid_t] = []
        var flipAfterAsk: pid_t?
        init(_ focused: [pid_t?]) { self.focused = focused }

        /// The next told pid (the last one repeats).
        func tell() -> pid_t? { focused.count > 1 ? focused.removeFirst() : focused.first ?? nil }
    }

    @Test func aReadWhoseAnswerFlipsToOurOwnProcessBetweenTheCheckAndTheAskReachesNoOwnProcess() {
        // The first look says another app, every later one says us: our panel became key during the read.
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

    // MARK: - Controls: real apps must not lose reads (they fail to compile until the seam exists, then pass)

    @Test(arguments: [Freeze362FocusedFieldTests.other, Freeze362FocusedFieldTests.launcher])
    func aReadOfAnotherProcessesFieldProceeds(pid: pid_t) {
        // `launcher`: a focused nonactivating panel of another process, reached though the system-wide path.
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

    // MARK: - The executable reaches it only through the seam

    /// `element()` and `element(in:)` decide by the seam; no function that creates the system-wide element reads its
    /// focused UI element (or hands it to `focusedElement(`): only the focused application's pid may be asked of it.
    @Test func theExecutableNeverAsksTheSystemWideElementForTheFocusedElement() throws {
        let file = "\(Source.executable)/FocusedField.swift"
        let functions = try Source.functions(in: file)
        // The woken-tree variant (`chromium: Bool`) already refuses our pid and asks an application's element.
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
