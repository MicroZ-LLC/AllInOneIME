import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices

struct LinesCaretAccess: Sendable {
    struct Told: Sendable {
        let text: String
        let caret: Int
    }

    var focused: @Sendable (_ app: String, _ wakesTree: Bool) -> FieldIdentity? = { app, wakesTree in
        SelectedText.focusedElement(in: app, chromium: wakesTree).map { FieldIdentity(element: $0) }
    }
    var told: @Sendable (FieldIdentity) -> Told? = { LinesCaret.told(by: $0) }
    var moveCaret: @Sendable (FieldIdentity, _ offset: Int) -> Void = { AgentFieldAccess.moveCaret(in: $0, to: $1) }
    var wasPressed: @Sendable (_ start: TimeInterval) -> Bool = { AgentFieldReaders().wasPressed(since: $0) }
}

enum LinesCaret {
    enum Place: Equatable { case unknown, after, short(by: Int) }

    @MainActor static var access = LinesCaretAccess()

    private static let looks: [Duration] = [.milliseconds(5), .milliseconds(10), .milliseconds(10), .milliseconds(10), .milliseconds(15),
                                            .milliseconds(20), .milliseconds(30), .milliseconds(50), .milliseconds(100), .milliseconds(200)]
    private static let emptyLinesAllowedFor = 32

    @MainActor
    static func placeAfter(_ inserted: String, in app: String, wakesTree: Bool) {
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
    }

    private static func follow(_ inserted: String, in app: String, wakesTree: Bool, _ access: LinesCaretAccess,
                               since start: TimeInterval) async -> Ending {
        var hasMoved = false
        var insertedIn: FieldIdentity?
        for pause in looks {
            try? await Task.sleep(for: pause)
            guard !access.wasPressed(start) else { break }
            guard let field = access.focused(app, wakesTree) else { continue }
            guard insertedIn.map({ $0 == field }) ?? true else { return hasMoved ? .moved : .fieldLeft }
            insertedIn = field
            guard let told = access.told(field) else { continue }
            switch place(of: inserted, in: told.text, caret: told.caret) {
            case .unknown: continue
            case .after:
                if hasMoved { return .moved }
            case let .short(missing):
                guard !access.wasPressed(start) else { return hasMoved ? .moved : .pressed }
                access.moveCaret(field, told.caret + missing)
                hasMoved = true
            }
        }
        if hasMoved { return .moved }
        return access.wasPressed(start) ? .pressed : .notShort
    }

    static func place(of inserted: String, in text: String, caret: Int) -> Place {
        let (wanted, all, breaks) = (withoutBreaks(inserted), withoutBreaks(text), inserted.filter(\.isNewline).count)
        guard breaks > 0, wanted.count > breaks, caret >= 0, all.firstRange(of: wanted) != nil else { return .unknown }
        let countingBreaks = withoutBreaks(String(decoding: text.utf16.prefix(caret), as: UTF16.self))
        if countingBreaks.reversed().starts(with: wanted.reversed()) { return .after }
        for emptyLines in 0...min(caret, emptyLinesAllowedFor) {
            let before = all.prefix(caret - emptyLines).reversed()
            if before.starts(with: wanted.reversed()) { return .after }
            if before.starts(with: wanted.dropLast(breaks).reversed()) { return .short(by: breaks) }
        }
        return .unknown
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
              let place = AgentFieldAccess.selected(from: range), place.isEmpty, let text = AgentFieldAccess.text(in: field) else { return nil }
        return LinesCaretAccess.Told(text: text, caret: place.lowerBound)
    }
}
