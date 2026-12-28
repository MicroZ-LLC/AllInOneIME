enum LateClickHarness {
    static let swift = #"""

    struct LateClick: Sendable {
        let name: String
        var pressed: TimeInterval?
        var released: TimeInterval
    }

    @MainActor
    enum LateClicks {
        nonisolated static var log: KeyOrderLog { KeyOrder.log }
        static let clicks = [
            LateClick(name: "longAgo", pressed: 0.6, released: 2), LateClick(name: "beforeTheLimit", pressed: 0.2, released: 1.6),
            LateClick(name: "justNow", pressed: 0.8, released: 1.2)]
        static let others = [
            LateClick(name: "none", released: 2), LateClick(name: "beforeTheLetter", pressed: -0.2, released: 2),
            LateClick(name: "beforeTheLetterShort", pressed: -0.2, released: 0.7)]
        nonisolated static let presses: [CGEventType] = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        static func run(_ way: String) {
            LateLetters.suggest()
            switch way {
            case "tap-late-click":
                for click in clicks { sayTyped(click) }
            case "tap-late-no-click":
                for click in others { sayTyped(click) }
            case "tap-late-closing": closesTheSuggestion()
            default: exit(3)
            }
        }

        nonisolated static func sinceCounted(_ type: CGEventType) -> TimeInterval {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type)
        }

        static func countersStandStill() {
            let types: [CGEventType] = [.tabletProximity, .tabletPointer, .otherMouseDragged, .rightMouseDragged, .scrollWheel, .keyDown]
            guard let quiet = types.max(by: { sinceCounted($0) < sinceCounted($1) }) else { return }
            for _ in 0..<2 { RecentInput.shared.handedOver(quiet, at: KeyOrder.now) }
        }

        nonisolated static func press() {
            RecentInput.shared.seen(.press)
            log.add(RecentInput.shared.used([.press], within: 0.1) ? "clicked" : "unseen")
        }

        static func typed(_ click: LateClick) -> String {
            var way = LateEdges.refused
            way.release = click.released
            defer { KeyOrder.theApp.sync {} }
            return LateEdges.afterASuggestion(LateEdges.l, typed: KeyOrder.typed, rest: KeyOrder.rest, way) {
                countersStandStill()
                if let pressed = click.pressed, pressed < 0 {
                    press()
                    Thread.sleep(forTimeInterval: -pressed)
                }
                LateLetters.press([LateEdges.l], way)
                guard let pressed = click.pressed, pressed > 0 else { return }
                let due = LateLetters.askedAt + pressed
                KeyOrder.theApp.async {
                    Thread.sleep(forTimeInterval: max(0, due - KeyOrder.now))
                    KeyOrder.page.selection = NSRange(location: 0, length: KeyOrder.page.document.length)
                    press()
                }
            }
        }

        static func asMeant(_ click: LateClick) -> Bool {
            guard LateLetters.turn == .refused else { return false }
            guard let pressed = click.pressed else { return true }
            guard let at = log.time("clicked") else { return false }
            guard pressed > 0 else { return at < LateLetters.askedAt }
            let gap = LateLetters.releasedAt - at
            return at > LateLetters.askedAt && gap > 0 && (gap > 1) == (click.released - pressed > 1)
        }

        static func sayTyped(_ click: LateClick) {
            var seen = Set<String>(), tries = 0
            for _ in 0..<8 where tries < 2 {
                let start = KeyOrder.now, text = typed(click)
                let clickedForReal = presses.contains { sinceCounted($0) < KeyOrder.now - start }
                let lateClick = (click.pressed ?? -1) > 0 && (log.time("clicked") ?? .infinity) > LateLetters.releasedAt
                if clickedForReal || lateClick || log.count("unseen") > 0 { continue }
                seen.insert(text)
                tries += asMeant(click) ? 1 : 0
            }
            OffMain.say(click.name, seen.sorted().joined(separator: " or "))
            OffMain.say("\(click.name).tries", tries)
        }

        static func closesTheSuggestion() {
            let b = LatePress(characters: "b", code: 11)
            LateLetters.say("alone", LateEdges.refused) { way in
                LateEdges.afterASuggestion(LateEdges.l, typed: KeyOrder.typed, rest: KeyOrder.rest, way) { LateLetters.press([b], way) }
            }
            LateLetters.say("selected", LateEdges.refused) { way in
                let text = LateEdges.afterASuggestion(LateEdges.l, typed: KeyOrder.typed, rest: KeyOrder.rest, way) {
                    LateEdges.pressThenSelectAll(b)
                }
                guard log.count("closed") == 1 else { return "\(text), the suggestion still open" }
                return log.count("selected") == 1 ? text : "\(text), ⌘A not left to the app"
            }
        }
    }
    """#
}
