import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices

struct ResultCaretAccess: Sendable {
    struct Selected: Sendable {
        let text: String
        let end: Int
    }

    var focused: @Sendable (_ app: String, _ wakesTree: Bool) -> FieldIdentity? = { app, wakesTree in
        SelectedText.focusedElement(in: app, chromium: wakesTree).map { FieldIdentity(element: $0) }
    }
    var selected: @Sendable (FieldIdentity) -> Selected? = { ResultCaret.selected(in: $0) }
    var moveCaret: @Sendable (FieldIdentity, _ offset: Int) -> Void = { AgentFieldAccess.moveCaret(in: $0, to: $1) }
    var wasPressed: @Sendable (_ start: TimeInterval) -> Bool = { AgentFieldReaders().wasPressed(since: $0) }
}

enum ResultCaret {
    @MainActor static var access = ResultCaretAccess()

    private static let looks: [Duration] = [.milliseconds(5), .milliseconds(10), .milliseconds(15), .milliseconds(20), .milliseconds(30),
                                            .milliseconds(40), .milliseconds(60), .milliseconds(80), .milliseconds(120), .milliseconds(200)]

    @MainActor
    static func placeAfter(_ result: String, in app: String, wakesTree: Bool, isSameField: @escaping @MainActor @Sendable () -> Bool) {
        let wanted = letters(of: result)
        guard !wanted.isEmpty else { return }
        let (access, start) = (access, ProcessInfo.processInfo.systemUptime)
        Task.detached(priority: .userInitiated) {
            let ending = await follow(wanted, in: app, wakesTree: wakesTree, access, since: start, isSameField: isSameField)
            let waited = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            log.notice("a result put in place of the selection: \(ending.rawValue, privacy: .public) (\(waited, privacy: .public) ms)")
        }
    }

    private enum Ending: String {
        case moved = "its selection taken off, the caret after it"
        case pressed = "a key or a click came first, the caret left alone"
        case fieldLeft = "another field has the focus by then, the caret left alone"
        case notSelected = "not seen selected, the caret left alone"
        case stillSelected = "still selected, the app didn't take the caret"
    }

    private static func follow(_ wanted: String, in app: String, wakesTree: Bool, _ access: ResultCaretAccess,
                               since start: TimeInterval, isSameField: @MainActor @Sendable () -> Bool) async -> Ending {
        var hasMoved = false
        var insertedIn: FieldIdentity?
        for pause in looks {
            try? await Task.sleep(for: pause)
            guard !access.wasPressed(start) else { return hasMoved ? .moved : .pressed }
            guard let field = access.focused(app, wakesTree) else { continue }
            guard insertedIn.map({ $0 == field }) ?? true else { return hasMoved ? .moved : .fieldLeft }
            if insertedIn == nil {
                guard await isSameField() else { return .fieldLeft }
                insertedIn = field
            }
            guard let selected = access.selected(field), letters(of: selected.text) == wanted else {
                if hasMoved { return .moved }
                continue
            }
            guard !access.wasPressed(start) else { return hasMoved ? .moved : .pressed }
            access.moveCaret(field, selected.end)
            hasMoved = true
        }
        return hasMoved ? .stillSelected : .notSelected
    }

    private static func letters(of text: String) -> String { text.filter { !$0.isWhitespace && $0 != "\u{FFFC}" } }

    static func selected(in field: FieldIdentity) -> ResultCaretAccess.Selected? {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.3)
        guard let range = SelectedText.selectedRange(of: element), let place = AgentFieldAccess.selected(from: range), !place.isEmpty,
              place.count <= SelectedText.maxRead else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String else { return nil }
        return ResultCaretAccess.Selected(text: text, end: place.upperBound)
    }
}
