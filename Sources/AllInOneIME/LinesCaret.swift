import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices

struct LinesCaretAccess: Sendable {
    struct Told: Sendable, Equatable {
        let text: String
        let caret: Int
        var selectedLength = 0
    }

    var focused: @Sendable (_ app: String, _ wakesTree: Bool) -> FieldIdentity? = { app, wakesTree in
        SelectedText.focusedElement(in: app, chromium: wakesTree).map { FieldIdentity(element: $0) }
    }
    var told: @Sendable (FieldIdentity) -> Told? = { LinesCaret.told(by: $0) }
    var moveCaret: @Sendable (FieldIdentity, _ offset: Int) -> Void = { AgentFieldAccess.moveCaret(in: $0, to: $1) }
    var wasPressed: @Sendable (_ start: TimeInterval) -> Bool = { AgentFieldReaders().wasPressed(since: $0) }
}

enum LinesCaret {
    enum Place: Equatable { case unknown, after, short(ofEnd: Int) }

    @MainActor static var access = LinesCaretAccess()

    private static let looks: [Duration] = [.milliseconds(5), .milliseconds(10), .milliseconds(10), .milliseconds(10), .milliseconds(15),
                                            .milliseconds(20), .milliseconds(30), .milliseconds(50), .milliseconds(100), .milliseconds(200)]
    private static let looksUntilTheInsertIsSeen = 7
    private static let emptyLinesAllowedFor = 32

    @MainActor
    static func followInsert(of inserted: String, in app: String, wakesTree: Bool) {
        let (access, start) = (access, ProcessInfo.processInfo.systemUptime)
        Task.detached(priority: .userInitiated) {
            let ending = await follow(inserted, in: app, wakesTree: wakesTree, access, since: start)
            let waited = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            log.notice("text with line breaks: \(ending.rawValue, privacy: .public) (\(waited, privacy: .public) ms)")
        }
    }

    private enum Ending: String {
        case moved = "the caret was short of its end, moved there"
        case pressed = "a key or a click came first, the caret left alone"
        case fieldLeft = "another field has the focus by then, the caret left alone"
        case notShort = "the caret not seen short of its end, left alone"
        case untold = "the app tells no caret, left alone"
    }

    private static func follow(_ inserted: String, in app: String, wakesTree: Bool, _ access: LinesCaretAccess,
                               since start: TimeInterval) async -> Ending {
        guard let field = access.focused(app, wakesTree), let before = access.told(field) else { return .untold }
        var hasMoved = false
        for (look, pause) in looks.enumerated() {
            try? await Task.sleep(for: pause)
            guard !access.wasPressed(start) else { break }
            guard let focused = access.focused(app, wakesTree) else { continue }
            guard focused == field else { return hasMoved ? .moved : .fieldLeft }
            guard let told = access.told(field), told.selectedLength == 0 else { continue }
            guard told != before || look >= looksUntilTheInsertIsSeen else { continue }
            switch told == before ? placeByText(of: inserted, told) : place(of: inserted, at: before.caret, told) {
            case .unknown: continue
            case .after: return hasMoved ? .moved : .notShort
            case let .short(end):
                guard !access.wasPressed(start) else { return hasMoved ? .moved : .pressed }
                access.moveCaret(field, end)
                hasMoved = true
            }
        }
        if hasMoved { return .moved }
        return access.wasPressed(start) ? .pressed : .notShort
    }

    static func place(of inserted: String, at start: Int, _ told: LinesCaretAccess.Told) -> Place {
        let wanted = withoutBreaks(inserted), lines = inserted.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let breaks = lines.count - 1
        let emptyLines = (start == 0 ? lines[...] : lines.dropFirst()).dropLast().count(where: \.isEmpty)
        let end = start + wanted.count + emptyLines
        guard breaks > 0, end - breaks >= start, withoutBreaks(told.text).firstRange(of: wanted) != nil else { return .unknown }
        return told.caret == end ? .after : told.caret == end - breaks ? .short(ofEnd: end) : .unknown
    }

    static func placeByText(of inserted: String, _ told: LinesCaretAccess.Told) -> Place {
        let (wanted, all) = (withoutBreaks(inserted), withoutBreaks(told.text))
        let beforeCaret = withoutBreaks(String(decoding: told.text.utf16.prefix(told.caret), as: UTF16.self))
        guard !beforeCaret.reversed().starts(with: wanted.reversed()) else { return .unknown }
        let places = all.indices.filter { all[$0...].starts(with: wanted) }
        func startsAtText(_ start: Int) -> Bool { places.contains { (0...emptyLinesAllowedFor).contains(start - $0) } }
        let lines = inserted.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let startIfAfter = told.caret - wanted.count - lines.dropFirst().dropLast().count(where: \.isEmpty)
        let startIfShort = startIfAfter + lines.count - 1
        guard startsAtText(startIfShort), !startsAtText(startIfAfter) else { return .unknown }
        return place(of: inserted, at: startIfShort, told)
    }

    private static func withoutBreaks(_ text: String) -> [UInt16] {
        let kept = text.filter { !$0.isNewline && $0 != "\u{FFFC}" }
        return Array(String(kept.map { $0.isWhitespace ? " " : $0 }).utf16)
    }

    static func told(by field: FieldIdentity) -> LinesCaretAccess.Told? {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.3)
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        guard subrole as? String != kAXSecureTextFieldSubrole, let range = SelectedText.selectedRange(of: element),
              let place = AgentFieldAccess.selected(from: range) else { return nil }
        return LinesCaretAccess.Told(text: AgentFieldAccess.text(in: field) ?? "", caret: place.lowerBound, selectedLength: place.count)
    }
}
