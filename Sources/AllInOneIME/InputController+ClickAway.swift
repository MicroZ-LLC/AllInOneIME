import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension AllInOneIMEInputController {
    @MainActor
    func draftOutlivesClick(at location: CGPoint?) -> Bool {
        let keeper = DraftKeeper.shared
        guard let location, composesOnlyADraft, composer.draftOutlivesFocus, let typed = keeper.elementTypedIn(by: self),
            let front = typed.front, let clicked = keeper.readers.clickedProcess(location)
        else { return false }
        return clicked != front && clicked != typed.identity?.process
    }

    @MainActor
    private var composesOnlyADraft: Bool {
        typingTask == nil && pendingReplace == nil && !hasMarkedText && !session.clipboardShown && !session.keepsDraft
    }
}

extension Composer {
    var draftOutlivesFocus: Bool {
        phase == .drafting && voice == .off && !selectionPending && translateMode == nil && pendingAccent == nil
            && hangul.isEmpty && codeWord == nil && draftCommand?.kind != .note
    }
}

enum ClickedApp {
    @MainActor
    static func process(at location: CGPoint) -> pid_t? {
        let point = NSPoint(x: location.x, y: FocusedField.screenTop - location.y)
        guard let window = described(NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)),
            let clicked = owner(of: window), !FocusedField.isOwn(clicked),
            let program = UpdateRelaunch.executablePath(of: clicked), !showsWindowsForOtherApps(program)
        else { return nil }
        return clicked
    }

    private static func owner(of window: [String: Any]) -> pid_t? {
        guard let layer = window[kCGWindowLayer as String] as? NSNumber,
            layer.int32Value < CGWindowLevelForKey(.mainMenuWindow)
        else { return nil }
        return (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
    }

    private static func described(_ number: Int) -> [String: Any]? {
        guard number > 0 else { return nil }
        var ids: [UnsafeRawPointer?] = [UnsafeRawPointer(bitPattern: UInt(number))]
        guard let list = CFArrayCreate(nil, &ids, 1, nil) else { return nil }
        return (CGWindowListCreateDescriptionFromArray(list) as? [[String: Any]])?.first
    }

    private static func showsWindowsForOtherApps(_ program: String) -> Bool {
        program.contains(".xpc/") || program.contains(".appex/")
    }
}
