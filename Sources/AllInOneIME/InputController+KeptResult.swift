import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

enum SharedKeptResults {
    static let store = KeptResultStore()
}

@MainActor
struct FieldNumbers {
    static var shared = FieldNumbers()

    private var known: [(element: FieldIdentity, number: Int)] = []
    private var last = 0

    mutating func number(of element: FieldIdentity, keeping kept: Int?) -> Int {
        if let found = known.first(where: { $0.element == element }) { return found.number }
        last += 1
        known = known.filter { $0.number == kept } + [(element, last)]
        return last
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func tellField(_ read: FieldRead, in app: FieldApp, caret: NSRange?) {
        var ticket: FieldTicket?
        if let element = read.field {
            if element.secure { SharedKeptResults.store.clear() }
            ticket =
                element.secure
                ? nil
                : FieldTicket(
                    element: FieldNumbers.shared.number(of: element, keeping: SharedKeptResults.store.element),
                    place: read.place)
        } else if read.told || !DraftKeeper.shared.caretMayNameTheField(app) {
            ticket = nil
        } else {
            let known = caret.flatMap { $0.location == NSNotFound ? nil : $0.location..<$0.location + $0.length }
            ticket = FieldTicket(caret: known)
        }
        if !FieldPlace.tellsConversationsApart(read.place, app: app.id) { ticket = nil }
        apply(session.fieldTold(ticket), client: client())
    }
}
