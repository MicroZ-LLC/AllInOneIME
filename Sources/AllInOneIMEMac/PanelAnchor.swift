import AllInOneIMECore
import CoreGraphics

public enum PanelAnchor {
    public static let reaskDelays: [Double] = [0.016, 0.033, 0.05, 0.1, 0.15, 0.3, 0.5, 0.8]

    public struct Field: Equatable, Sendable {
        public var client: ObjectIdentifier
        public var app: String?
        public var session: Int

        public init(client: ObjectIdentifier, app: String?, session: Int) {
            (self.client, self.app, self.session) = (client, app, session)
        }
    }

    public struct Accessibility: Equatable, Sendable {
        public var caret: CGRect?
        public var window: CGRect?
        public var page: CGRect?
        public var timedOut = false

        public init(caret: CGRect? = nil, window: CGRect? = nil, page: CGRect? = nil, timedOut: Bool = false) {
            (self.caret, self.window, self.page, self.timedOut) = (caret, window, page, timedOut)
        }
    }

    public enum Source: String, Sendable {
        case field
        case accessibility
        case last
        case told
    }

    public struct Placement: Equatable, Sendable {
        public var rect: CGRect
        public var source: Source
        public var reasks: Bool { source != .field }

        public init(rect: CGRect, source: Source) {
            (self.rect, self.source) = (rect, source)
        }
    }

    public static func trusted(_ rect: CGRect, screens: [CGRect], window: CGRect? = nil, page: CGRect? = nil, edges: Bool = true) -> Bool {
        guard rect.minX.isFinite, rect.minY.isFinite, rect.width.isFinite, rect.height.isFinite,
            rect.height > 1, rect.origin != .zero
        else { return false }
        if !screens.isEmpty, !screens.contains(where: { $0.intersects(rect.insetBy(dx: -2, dy: -2)) }) { return false }
        if edges,
            screens.contains(where: {
                abs(rect.minX - $0.minX) <= 2 && $0.insetBy(dx: -2, dy: -2).contains(CGPoint(x: rect.minX, y: rect.midY))
            })
        {
            return false
        }
        if edges, let window, atLeftEdgeNearTop(rect, of: window) { return false }
        return ![window, page].contains { $0.map { atTopLeft(rect, of: $0) } == true }
    }

    public static func onScreen(_ rect: CGRect, screens: [CGRect]) -> Bool {
        screens.isEmpty || screens.contains { $0.intersects(rect.insetBy(dx: -2, dy: -2)) }
    }

    static let log = CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

    static func atTopLeft(_ rect: CGRect, of frame: CGRect) -> Bool {
        abs(rect.minX - frame.minX) <= 2 && abs(rect.maxY - frame.maxY) <= 2
    }

    static let pageTopBelowWindowTop: CGFloat = 220

    static func atLeftEdgeNearTop(_ rect: CGRect, of window: CGRect) -> Bool {
        abs(rect.minX - window.minX) <= 2 && rect.maxY <= window.maxY + 2 && rect.maxY >= window.maxY - pageTopBelowWindowTop
    }

    public static func appKit(_ rect: CGRect, top: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: top - rect.minY - rect.height, width: rect.width, height: rect.height)
    }

    public static func accessibilityCaret(location: Int, length: Int, bounds: (_ location: Int, _ length: Int) -> CGRect?) -> CGRect? {
        guard location >= 0, length >= 0, length <= Int.max - location else { return nil }
        if length > 0 { return bounds(location + length - 1, 1) }
        if let caret = bounds(location, 0), caret.height > 1 { return caret }
        guard let previous = bounds(location - 1, 1) else { return nil }
        return CGRect(x: previous.maxX, y: previous.minY, width: 0, height: previous.height)
    }

    public struct Memory: Sendable {
        public private(set) var field: Field?
        public private(set) var last: CGRect?
        public private(set) var window: CGRect?
        public private(set) var page: CGRect?
        public private(set) var accessibilityGivenUp = false
        public private(set) var windowAsked = false

        public init() {}

        public mutating func enter(_ field: Field) {
            guard field != self.field else { return }
            self = Memory()
            self.field = field
        }

        public mutating func forget() { self = Memory() }

        public mutating func learnWindow(_ read: () -> (frame: CGRect?, timedOut: Bool)?) {
            guard window == nil, !windowAsked, !accessibilityGivenUp else { return }
            windowAsked = true
            guard let told = read() else { return }
            window = told.frame
            accessibilityGivenUp = told.timedOut
        }

        public mutating func learned(window told: (frame: CGRect?, timedOut: Bool)) {
            guard window == nil else { return }
            window = told.frame
            accessibilityGivenUp = accessibilityGivenUp || told.timedOut
        }

        @discardableResult
        public mutating func place(
            _ told: CGRect, screens: [CGRect], edges: Bool = true,
            accessibility: () -> Accessibility?
        ) -> Placement {
            if trusted(told, screens: screens, window: window, page: page, edges: edges) {
                last = told
                return Placement(rect: told, source: .field)
            }
            if !accessibilityGivenUp, let read = accessibility() {
                window = read.window ?? window
                page = read.page ?? page
                accessibilityGivenUp = read.timedOut || read.caret == nil
                if let caret = read.caret, let window, trusted(caret, screens: screens, window: window, page: page),
                    window.insetBy(dx: -2, dy: -2).contains(CGPoint(x: caret.midX, y: caret.midY))
                {
                    return Placement(rect: caret, source: .accessibility)
                }
            }
            if let last {
                if onScreen(last, screens: screens) { return Placement(rect: last, source: .last) }
                log.notice("panel anchor: the field's last rect is on no screen now (\(screens.count) screens), dropped")
                self.last = nil
            }
            return Placement(rect: told, source: .told)
        }

        public mutating func reasked(_ told: CGRect, screens: [CGRect], edges: Bool = true) -> CGRect? {
            guard trusted(told, screens: screens, window: window, page: page, edges: edges) else { return nil }
            last = told
            return told
        }
    }
}
