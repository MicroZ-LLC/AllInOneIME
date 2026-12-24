import AllInOneIMECore

public enum FrontContextWays {
    public static func context(app: String, name: String, read: FrontContext.Source?,
                               mayReadWindow: () -> Bool = { true },
                               window: () -> FrontContext.Source?) -> FrontContext? {
        if let context = nonEmpty(read, name) { return context }
        if case let .page(page)? = read, page.scoped { return nil }
        guard AppClass(app: app) != .chat, mayReadWindow() else { return nil }
        return window().map { FrontContext(app: name, source: $0) }
    }

    private static func nonEmpty(_ source: FrontContext.Source?, _ name: String) -> FrontContext? {
        guard let source else { return nil }
        let context = FrontContext(app: name, source: source)
        return context.isEmpty ? nil : context
    }
}
