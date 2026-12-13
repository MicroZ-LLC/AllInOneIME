import Foundation
import Testing
import AllInOneIMETestSupport
@testable import AllInOneIMECore

/// `@reportissue`'s event trace (`ReportTrace`, 0.7.8): the last 50 events, their kinds and times, never what was typed;
/// and the recent problems it lists (`RecentProblems`).
struct ReportTraceTests {
    // MARK: - The ring

    @Test func keepsTheLastFiftyOldestFirst() {
        var trace = ReportTrace()
        for i in 0..<60 { trace.record(.commit(i), at: Double(i)) }
        #expect(trace.entries.count == ReportTrace.capacity && ReportTrace.capacity == 50)
        #expect(trace.entries.first == ReportTrace.Entry(.commit(10), at: 10) && trace.entries.last?.event == .commit(59))
        trace.clear()
        #expect(trace.entries.isEmpty)
    }

    @Test func pausedIsOneEntryForASpan() {
        var trace = ReportTrace()
        trace.record(.key(.letter), at: 1)
        for t in 2...9 { trace.record(.paused, at: Double(t)) }
        trace.record(.key(.enter), at: 10)
        trace.record(.paused, at: 11)
        #expect(trace.entries.map(\.event) == [.key(.letter), .paused, .key(.enter), .paused])
    }

    @Test func linesSayHowLongBeforeAndCountARun() {
        var trace = ReportTrace()
        trace.record(.triggerTyped, at: 0)
        for t in 1...5 { trace.record(.key(.letter), at: Double(t)) }
        trace.record(.candidatesShown(9), at: 5)
        trace.record(.key(.space), at: 6)
        trace.record(.candidatePicked(0), at: 6)
        trace.record(.commit(2), at: 6.5)
        #expect(trace.lines(at: 10) == ["-10.0s trigger typed", "-9.0s letter ×5", "-5.0s candidates shown (9)", "-4.0s space",
                                        "-4.0s candidate picked (1)", "-3.5s commit (2 chars)"])
        // Before the last trigger typed: what led to a report started by typing its command.
        trace.record(.triggerTyped, at: 8)
        trace.record(.key(.letter), at: 9)
        #expect(trace.lines(at: 10, beforeTrigger: true).count == 6 && trace.lines(at: 10).count == 8)
        #expect(ReportTrace().lines(at: 0).isEmpty)
    }

    @Test func everyEventHasAName() {
        let events: [ReportTrace.Event] = [.triggerTyped, .draftOpened, .draftClosed, .panelShown, .panelHidden, .key(.escape),
                                           .candidatesShown(3), .candidatePicked(2), .commandPicked("generate"), .commit(4),
                                           .aiStarted, .aiFinished, .aiFailed("http 429 -"), .frontAppChanged, .paused]
        #expect(events.map(\.name) == ["trigger typed", "draft opened", "draft closed", "panel shown", "panel hidden", "Esc",
                                       "candidates shown (3)", "candidate picked (3)", "command picked (generate)",
                                       "commit (4 chars)", "AI request started", "AI request finished",
                                       "AI request failed (http 429 -)", "front app changed", "paused"])
    }

    // MARK: - Keys: their class, never what they type

    @Test func aKeyIsItsClass() {
        func name(_ key: KeyEvent) -> String { ReportTrace.KeyClass(key).name }
        #expect(name(k("q")) == "letter" && name(k("Q", mods: .shift)) == "letter" && name(k("é")) == "letter" && name(k("ㄅ")) == "letter")
        #expect(name(k("7")) == "digit" && name(k(",")) == "punctuation" && name(k("@", mods: .shift)) == "punctuation")
        #expect(name(spaceKey) == "space" && name(enterKey) == "⏎" && name(escKey) == "Esc")
        #expect(name(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}")) == "⌫")
        #expect(name(KeyEvent(keyCode: VirtualKey.tab, characters: "\t")) == "⇥")
        #expect(name(KeyEvent(keyCode: VirtualKey.left, characters: "")) == "arrow")
        // Combos: the modifiers' symbols, then the class; Shift counts only on a key that types nothing.
        #expect(name(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)) == "⇧⏎")
        #expect(name(k("v", mods: .command)) == "⌘ letter" && name(k("1", mods: [.control, .option])) == "⌃⌥ digit")
        #expect(name(KeyEvent(keyCode: VirtualKey.left, characters: "", modifiers: [.option, .shift])) == "⌥⇧ arrow")
        #expect(ReportTrace.KeyClass.tap(.option).name == "⌥" && ReportTrace.KeyClass.tap(.shift).name == "⇧")
    }

    @Test func noCharacterTypedIsInTheTrace() {
        var trace = ReportTrace()
        let typed = "Secret42 pass: hunter2!"
        for (i, character) in typed.enumerated() {
            trace.record(.key(ReportTrace.KeyClass(k(String(character)))), at: Double(i))
        }
        trace.record(.commit(typed.count), at: 30)
        let lines = trace.lines(at: 40).joined(separator: "\n")
        for word in ["Secret", "hunter", "42", "pass", "!"] { #expect(!lines.contains(word), "\(word) is in the trace") }
        #expect(lines.contains("letter ×6") && lines.contains("digit ×2") && lines.contains("commit (23 chars)"))
    }

    // MARK: - The recorder

    @Test func theRecorderFollowsThePanelTheAppAndATap() {
        let recorder = ReportTraceRecorder()
        recorder.panel(shown: true, at: 1, paused: false)
        recorder.panel(shown: true, at: 2, paused: false)  // still shown: nothing new
        recorder.panel(shown: false, at: 3, paused: false)
        recorder.focused("com.example.a", at: 4, paused: false)  // the first app: nothing changed yet
        recorder.focused("com.example.a", at: 5, paused: false)
        recorder.focused("com.example.b", at: 6, paused: false)
        // ⌥ down and up alone: a tap; ⌥ held for a key: none.
        recorder.modifiers(.modifier(.option, .left), down: [.option, .leftOption], at: 7, paused: false)
        recorder.modifiers(.modifier(.option, .left), down: [], at: 7.1, paused: false)
        recorder.modifiers(.modifier(.option, .left), down: [.option], at: 8, paused: false)
        recorder.keyDown()
        recorder.modifiers(.modifier(.option, .left), down: [], at: 8.2, paused: false)
        // Paused: followed, not kept.
        recorder.panel(shown: true, at: 9, paused: true)
        recorder.focused("com.example.c", at: 9, paused: true)
        #expect(recorder.trace.entries.map(\.event) == [.panelShown, .panelHidden, .frontAppChanged, .key(.tap(.option))])
        recorder.panel(shown: false, at: 10, paused: false)
        #expect(recorder.trace.entries.last?.event == .panelHidden)
        recorder.clear()
        #expect(recorder.trace.entries.isEmpty)
    }

    // MARK: - Recent problems

    @Test func onlyOwnFramesBySymbolName() {
        let stack = [
            "0   CoreFoundation                      0x000000018a1b2c3d __exceptionPreprocess + 164",
            "1   libobjc.A.dylib                     0x0000000189f0e7a8 objc_exception_throw + 60",
            "2   AllInOneIME                         0x0000000104f0b2c8 $s11AllInOneIME15InputControllerC6handleyyF + 100",
            "3   AllInOneIME                         0x0000000104f0b2c8 $s11AllInOneIME15InputControllerC6handleyyF + 100",
            "4   AllInOneIME                         0x0000000104f0a000 0x104f0a000 + 4096",
            "5   AllInOneIME                         0x0000000104f0a100 $s15AllInOneIMECore7ComposerC3keyyyF + 12",
            "6   /Users/jane/Secret/AllInOneIME      0x0000000104f0a100 $s4Jane6secretyyF + 12",
            "7   AllInOneIME                         0x0000000104f0a200 -[Foo bar:baz:] + 4",
            "8   AllInOneIME                         0x0000000104f0a300 $s11AllInOneIME4mainyyF + 1",
            "9   AllInOneIME                         0x0000000104f0a300 $s11AllInOneIME4lastyyF + 1",
        ]
        #expect(RecentProblems.ownFrames(stack) == ["$s11AllInOneIME15InputControllerC6handleyyF", "$s15AllInOneIMECore7ComposerC3keyyyF",
                                                     "$s11AllInOneIME4mainyyF"])
        // MainThreadStack's lines: the image, the symbol, the offset.
        #expect(RecentProblems.ownFrames(["AllInOneIME $s11AllInOneIME3fooyyF + 8", "libsystem_kernel.dylib mach_msg2_trap + 8",
                                          "AllInOneIME + 0x1234"]) == ["$s11AllInOneIME3fooyyF"])
    }

    @Test func problemsOfTheLastDayByKindWithoutPathsOrReasons() {
        var problems = RecentProblems()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        problems.record(.hang, stack: ["AllInOneIME $s11AllInOneIME4waityyF + 8"], at: now.addingTimeInterval(-25 * 3600))  // too old
        problems.record(.hang, stack: ["AllInOneIME $s11AllInOneIME4waityyF + 8", "/Users/jane/x.dylib sym + 1"],
                        at: now.addingTimeInterval(-2.5 * 3600))
        problems.record(.exception, name: "NSInvalidArgumentException", stack: [], at: now.addingTimeInterval(-300))
        problems.record(.exception, name: "reason: jane@example.com typed this", stack: [], at: now.addingTimeInterval(-60))
        let lines = problems.lines(now: now)
        #expect(lines == ["Recent problems (24 h): 1 hang, 2 exceptions", "exception 1 min ago", "exception NSInvalidArgumentException 5 min ago",
                          "hang 2.5 h ago: $s11AllInOneIME4waityyF"])
        #expect(RecentProblems().lines(now: now).isEmpty)
        // At most `limit` kept, `listed` listed.
        for i in 0..<70 { problems.record(.hang, stack: [], at: now.addingTimeInterval(Double(-i))) }
        #expect(problems.problems.count == RecentProblems.limit && problems.lines(now: now).count == RecentProblems.listed + 1)
    }
}
