import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

struct LateText {
    typealias Put = @MainActor (AllInOneIMEInputController) -> Void

    var rest: Put?
    var words: [Put] = []
    var task: Task<Void, Never>?

    var isEmpty: Bool { rest == nil && words.isEmpty }
}

extension AllInOneIMEInputController {
    static let clickSettles = 0.3
    private static let comparedAfterClick = 200

    @MainActor
    func textForThisField(after event: SessionEvent, client: IMKTextInput? = nil) -> [SessionOutput] {
        let target = client ?? clientOverride ?? self.client()
        let spoke = composer.voice != .off
        let outputs = session.handle(event).outputs
        let clicked = if case .pointerDown = event { true } else { false }
        guard clicked && spoke || SecureInput.blocksComposing(target) else { return outputs }
        var (kept, words) = ([SessionOutput](), "")
        for output in outputs {
            switch output {
            case let .commit(text), let .commitAfterKey(text), let .typeOut(text), let .replace(text, _): words += text
            default: kept.append(output)
            }
        }
        let heard = words
        if !heard.isEmpty {
            late.words.append { controller in
                guard controller.insertUnlessPassword(heard, into: target) else {
                    return log.notice("text that came late is dropped: a password field has the focus")
                }
            }
            waitForClickToSettle()
        }
        return kept
    }

    @MainActor
    func insertUnlessPassword(_ text: String, into client: IMKTextInput?) -> Bool {
        guard !SecureInput.blocksComposing(client) else { return false }
        insert(text, into: client)
        return true
    }

    @MainActor
    func insertRest(_ rest: String, in field: TypingField) {
        let terminal = Self.isTerminal(field.client)
        guard field.clicked else {
            guard !SecureInput.blocksComposing(field.client) else { return }
            return insert(rest, into: field.client, replacing: field.firstRange ?? Self.notFound)
        }
        let typed = typist.typing.text(from: max(0, typist.typing.length - Self.comparedAfterClick))
        let end = typist.start + typist.typing.length
        let there = NSRange(location: end - typed.utf16.count, length: typed.utf16.count)
        let session = fieldSession
        late.rest = { controller in
            guard controller.fieldSession == session, !SecureInput.blocksComposing(field.client),
                  terminal || !typed.isEmpty && field.read(there) == typed else {
                return log.notice("typing out: the rest dropped (after the click the field isn't known to be the same)")
            }
            controller.insert(rest, into: field.client, replacing: terminal ? Self.notFound : NSRange(location: end, length: 0))
        }
        if keysWhileStopping.isEmpty { waitForClickToSettle() } else { putLateText() }
    }

    @MainActor
    func waitForClickToSettle() {
        late.task?.cancel()
        guard !late.isEmpty else { return }
        let sleep = typeOutSleep
        late.task = Task { @MainActor in
            await sleep(Self.clickSettles)
            guard !Task.isCancelled else { return }
            self.putLateText()
        }
    }

    @MainActor
    func putLateText() {
        guard !late.isEmpty else { return }
        let held = late
        late = LateText()
        held.task?.cancel()
        held.rest?(self)
        held.words.forEach { $0(self) }
    }

    @MainActor
    func keyBeforeLateText(_ event: NSEvent) -> Bool {
        let dropsRest = event.keyCode == VirtualKey.escape && late.rest != nil
        if dropsRest { late.rest = nil }
        putLateText()
        return dropsRest
    }
}
