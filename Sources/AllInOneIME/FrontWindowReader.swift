import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import Foundation

/// The visible text of the focused window of any app (`FrontContextReader`'s last way): its focused window, walked
/// through Accessibility (`FrontWindowWalk`, which decides what is kept) within `deadline` and
/// `PageContextReader.elementLimit` elements. Off the main thread.
struct FrontWindowReader {
    let deadline: TimeInterval

    init(deadline: TimeInterval) { self.deadline = deadline }

    /// The focused window of `application` as the window's text; nil without one.
    func read(_ application: AXUIElement) -> FrontContext.Source? {
        guard let window = ConversationReader.element(application, kAXFocusedWindowAttribute, by: deadline, perCall: 0.25)
        else { return nil }
        let title = ConversationReader.string(window, kAXTitleAttribute, by: deadline, perCall: 0.1)
        var walk = FrontWindowWalk(tree: AXTree(deadline: deadline), elements: PageContextReader.elementLimit)
        return walk.read(window, title: title)
    }
}
