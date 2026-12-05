import CoreGraphics

/// What the walks over the window in front read of an app's Accessibility tree (`ConversationWalk`, `FrontWindowWalk`):
/// in the input method, an app's elements, each call bounded by what is left of the reader's deadline; in tests, a
/// fixture's tree, the shape of one read from a real app. The walks decide what is read and kept; this only answers.
public protocol AccessibilityTree {
    associatedtype Element

    /// Whether the reader's time is up: the walks ask nothing more then.
    var timeUp: Bool { get }
    /// `name` of `element` where it is a string (an address: its string), trimmed; nil where it is empty, not told, or
    /// not told in time.
    func string(_ element: Element, _ name: String) -> String?
    /// The strings among `names` of `element`, by name, as told (not trimmed), in one call.
    func strings(_ element: Element, _ names: [String]) -> [String: String]
    func parent(of element: Element) -> Element?
    func children(of element: Element) -> [Element]
    /// On the screen, top-left origin; nil where not told.
    func frame(of element: Element) -> CGRect?
    /// The part of a field's text on screen; nil where the field doesn't tell it.
    func visibleText(of element: Element) -> String?
    /// Whether `element` is a password field; one that can't be told in time counts as one.
    func isSecure(_ element: Element) -> Bool
    /// Whether `element` tells a selected text range (a field text is typed in, whatever its role); not where it
    /// couldn't be asked in time.
    func selectsText(_ element: Element) -> Bool
    func same(_ element: Element, _ other: Element) -> Bool
}
