import CoreGraphics

public enum AccessibilityAnswer<Value> {
    case told(Value)
    case unanswered
    case timeUp

    public func map<Other>(_ transform: (Value) -> Other) -> AccessibilityAnswer<Other> {
        switch self {
        case let .told(value): return .told(transform(value))
        case .unanswered: return .unanswered
        case .timeUp: return .timeUp
        }
    }
}

extension AccessibilityAnswer: Equatable where Value: Equatable {}
extension AccessibilityAnswer: Sendable where Value: Sendable {}

public protocol AccessibilityTree {
    associatedtype Element

    var timeUp: Bool { get }
    func string(_ element: Element, _ name: String) -> String?
    func answer(_ element: Element, _ name: String) -> AccessibilityAnswer<String?>
    func answer(childrenOf element: Element) -> AccessibilityAnswer<[Element]>
    func answer(focusOf element: Element) -> AccessibilityAnswer<Bool>
    func strings(_ element: Element, _ names: [String]) -> [String: String]
    func parent(of element: Element) -> Element?
    func children(of element: Element) -> [Element]
    func frame(of element: Element) -> CGRect?
    func visibleText(of element: Element) -> String?
    func selectsText(_ element: Element) -> Bool
    func same(_ element: Element, _ other: Element) -> Bool
}
