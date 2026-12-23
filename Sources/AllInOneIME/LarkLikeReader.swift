import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import ApplicationServices

struct LarkLikeReader: ChatAppReader {
    private var known: ChromiumApps.Known { AllInOneIMEInputController.chromiumApps }

    func wakes(_ app: String) -> Bool { known.isUnsettled(app) && !known.listingFailed(app) || known.isBrandedChromium(app) }

    func hasButtonsBesideTheText(_ app: String) -> Bool { known.isBrandedChromium(app) }

    func claim(_ app: String, by limit: TimeInterval) -> ChatAppClaim {
        while known.isUnsettled(app) {
            guard !known.listingFailed(app), ProcessInfo.processInfo.systemUptime + 0.1 < limit else { return .undecided }
            // swiftlint:disable:next blocking_call - the reader's own thread, never the main one
            Thread.sleep(forTimeInterval: 0.1)
        }
        return known.isBrandedChromium(app) ? .own : .others
    }

    func read(app: String, pid: pid_t, by deadline: TimeInterval) throws -> FrontContext? {
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? app
        PageContextReader.wake(pid: pid)
        defer { PageContextReader.release(pid: pid) }
        PageContextReader.boundCalls()
        let focus = Self.settledFocus(AXUIElementCreateApplication(pid), by: deadline)
        guard !SecureInput.isOn else { throw FrontContextRefusal.privateField }
        switch focus {
        case .none: throw FrontContextRefusal.privateField
        case .password: throw FrontContextRefusal.passwordField
        case let .conversation(source): return FrontContextWays.context(app: app, name: name, read: source) { nil }
        case let .otherField(field):
            switch FrontContextReader.passwordState(field, by: deadline) {
            case false: return nil
            case true: throw FrontContextRefusal.passwordField
            case nil: throw FrontContextRefusal.privateField
            }
        }
    }

    enum SettledFocus {
        case none, password, conversation(FrontContext.Source), otherField(AXUIElement)
    }

    static func settledFocus(_ application: AXUIElement, by deadline: TimeInterval) -> SettledFocus {
        var wait = ComposerWait()
        while true {
            guard !SecureInput.isOn else { return .none }
            switch focusPoll(application, by: deadline) {
            case .unanswered: if wait.graceOver { return .none }
            case .nothing: wait = ComposerWait()
            case let .focused(focused, role):
                let subrole = ConversationReader.string(focused, kAXSubroleAttribute, by: deadline, perCall: 0.25)
                if role == kAXTextAreaRole as String {
                    switch takeSettled(focused, in: application, wait: &wait, by: deadline) {
                    case let .taken(source): return .conversation(source)
                    case .password: return .password
                    case .refused: return .none
                    case .waiting: break
                    }
                } else if FrontWindowNodes.isFocusedField(role: role, subrole: subrole,
                                                          editable: FrontContextReader.isEdited(focused, by: deadline)) {
                    return .otherField(focused)
                } else {
                    wait = ComposerWait()
                }
            }
            guard ProcessInfo.processInfo.systemUptime + 0.1 < deadline else { return .none }
            // swiftlint:disable:next blocking_call - the reader's own thread, never the main one
            Thread.sleep(forTimeInterval: 0.1)
        }
    }
}

extension AXTree: FocusTellingTree {
    func answer(focusOf element: AXUIElement) -> AccessibilityAnswer<Bool> {
        let perCall: TimeInterval = 0.05
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return .timeUp }
        switch LarkLikeReader.attribute(element, kAXFocusedAttribute, by: deadline, perCall: perCall) {
        case let .value(value): return .told((value as? Bool) ?? false)
        case .nothing: return .told(false)
        case .unanswered: return left < perCall ? .timeUp : .unanswered
        }
    }
}
