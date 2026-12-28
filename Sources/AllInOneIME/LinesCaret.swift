import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices
import InputMethodKit

struct LinesCaretAccess: Sendable {
    var focused: @Sendable (_ app: String, _ wakesTree: Bool) -> FieldIdentity? = { app, wakesTree in
        SelectedText.focusedElement(in: app, chromium: wakesTree).map { FieldIdentity(element: $0) }
    }
    var caret: @Sendable (FieldIdentity) -> Int? = { LinesCaret.caret(in: $0) }
    var moveCaret: @Sendable (FieldIdentity, _ offset: Int) -> Void = { AgentFieldAccess.moveCaret(in: $0, to: $1) }
    var wasPressed: @Sendable (_ start: TimeInterval) -> Bool = { AgentFieldReaders().wasPressed(since: $0) }
}

@MainActor
struct LinesCaret {
    enum Place: Equatable { case unknown, after, short(by: Int) }

    static var access = LinesCaretAccess()

    private static let looks: [Duration] = [.milliseconds(5), .milliseconds(5), .milliseconds(10), .milliseconds(10), .milliseconds(10),
                                            .milliseconds(10), .milliseconds(20), .milliseconds(30), .milliseconds(50), .milliseconds(100),
                                            .milliseconds(200)]
    private static let looksUntilSettled = 3
    private static let readsPastTheEnd = 3

    let inserted: String
    let app: String
    let wakesTree: Bool
    let client: IMKTextInput
    let start: Int
    let isSameField: @MainActor () -> Bool

    private var breaks: Int { inserted.filter(\.isNewline).count }
    private var length: Int { (inserted as NSString).length }

    enum Ending: String {
        case moved = "the caret was short of its end, moved there"
        case pressed = "a key or a click came first, the caret left alone"
        case fieldLeft = "another field has the focus by then, the caret left alone"
        case notShort = "the caret not seen short of its end, left alone"
        case stillShort = "the caret is still short of its end, the app didn't take it"
    }

    func follow() {
        let started = ProcessInfo.processInfo.systemUptime
        Task { @MainActor in
            let result = await ending(since: started)
            let waited = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
            log.notice("text with line breaks: \(result.rawValue, privacy: .public) (\(waited, privacy: .public) ms)")
        }
    }

    private func ending(since started: TimeInterval) async -> Ending {
        let access = Self.access
        var hasMoved = false
        var lastTold: Int?
        var looksAfter = 0
        for pause in Self.looks {
            try? await Task.sleep(for: pause)
            guard isSameField() else { return hasMoved ? .moved : .fieldLeft }
            guard !access.wasPressed(started) else { return hasMoved ? .moved : .pressed }
            let place = place()
            looksAfter = place == .after ? looksAfter + 1 : 0
            switch place {
            case .unknown: continue
            case .after:
                if hasMoved { return .moved }
                if looksAfter == Self.looksUntilSettled { return .notShort }
            case let .short(missing):
                guard !hasMoved else { continue }
                let told = await toldCaret(access)
                guard let told, told == lastTold else {
                    lastTold = told
                    continue
                }
                guard isSameField(), !access.wasPressed(started) else { return .pressed }
                await moveCaret(to: told + missing, access)
                hasMoved = true
            }
        }
        return hasMoved ? .stillShort : .notShort
    }

    func place() -> Place {
        let caret = client.selectedRange(), wanted = Self.letters(of: inserted)
        guard breaks > 0, caret.length == 0, caret.location != NSNotFound, let asTyped = told(length) else { return .unknown }
        guard Self.letters(of: asTyped) != wanted else { return caret.location == start + length ? .after : .unknown }
        guard let longest = longestTold(), let whole = Self.end(of: wanted, in: longest), whole > length else { return .unknown }
        guard caret.location < start + whole else { return .after }
        guard caret.location > start, let missing = missing(from: caret.location, to: start + whole) else { return .unknown }
        return .short(by: missing)
    }

    private func missing(from caret: Int, to end: Int) -> Int? {
        guard let rest = client.attributedSubstring(from: NSRange(location: caret - 1, length: end - caret + 1))?.string else { return nil }
        let isOnEmptyLine = rest.first?.isNewline == true
        let lines = rest.dropFirst().split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        let emptyLinesPassed = stride(from: 2, to: lines.count - 1, by: 2).count(where: { lines[$0].isEmpty })
        let startsPassingOne = isOnEmptyLine && lines.count > 1 && lines[0].isEmpty
        return lines.reduce(emptyLinesPassed + (startsPassingOne ? 1 : 0)) { $0 + $1.utf16.count }
    }

    private func told(_ length: Int) -> String? {
        client.attributedSubstring(from: NSRange(location: start, length: length))?.string
    }

    private func longestTold() -> String? {
        let longest = length + breaks
        return (max(length + 1, longest - Self.readsPastTheEnd)...longest).reversed().lazy.compactMap { told($0) }.first
    }

    nonisolated private static func end(of wanted: [Character], in told: String) -> Int? {
        var end = 0, held = 0
        for character in told {
            end += character.utf16.count
            guard let letter = letter(character) else { continue }
            guard held < wanted.count, wanted[held] == letter else { return nil }
            held += 1
            if held == wanted.count { return end }
        }
        return nil
    }

    nonisolated private static func letters(of text: String) -> [Character] { text.compactMap { letter($0) } }

    nonisolated private static func letter(_ character: Character) -> Character? {
        guard !character.isNewline, character != "\u{FFFC}" else { return nil }
        return character.isWhitespace ? " " : character
    }

    private func toldCaret(_ access: LinesCaretAccess) async -> Int? {
        let (app, wakesTree) = (app, wakesTree)
        return await Task.detached(priority: .userInitiated) { access.focused(app, wakesTree).flatMap(access.caret) }.value
    }

    private func moveCaret(to offset: Int, _ access: LinesCaretAccess) async {
        let (app, wakesTree) = (app, wakesTree)
        await Task.detached(priority: .userInitiated) {
            guard let field = access.focused(app, wakesTree) else { return }
            access.moveCaret(field, offset)
        }.value
    }

    nonisolated static func caret(in field: FieldIdentity) -> Int? {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.3)
        guard let range = SelectedText.selectedRange(of: element), let place = AgentFieldAccess.selected(from: range),
              place.isEmpty else { return nil }
        return place.lowerBound
    }
}
