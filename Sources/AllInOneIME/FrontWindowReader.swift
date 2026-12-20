import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
import Foundation

struct FrontWindowReader {
    let deadline: TimeInterval

    init(deadline: TimeInterval) { self.deadline = deadline }

    func read(_ application: AXUIElement) -> FrontContext.Source? {
        guard let window = ConversationReader.element(application, kAXFocusedWindowAttribute, by: deadline, perCall: 0.25)
        else { return nil }
        let title = ConversationReader.string(window, kAXTitleAttribute, by: deadline, perCall: 0.1)
        var walk = FrontWindowWalk(tree: AXTree(deadline: deadline), elements: PageContextReader.elementLimit)
        return walk.read(window, title: title)
    }
}
