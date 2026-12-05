import AllInOneIMECore

/// What the reader of the window in front gives once the app's own way has read (`FrontContextReader.read`: a chat's
/// conversation, a page, Finder's files): what that way read, else the window's text, read only then.
public enum FrontContextWays {
    /// What is read of the window in front of `app` (its bundle id), named `name`: `read` (what the app's way read), else
    /// `window()`; nil where neither has text (nothing readable).
    public static func context(app: String, name: String, read: FrontContext.Source?,
                               window: () -> FrontContext.Source?) -> FrontContext? {
        nonEmpty(read, name) ?? nonEmpty(window(), name)
    }

    private static func nonEmpty(_ source: FrontContext.Source?, _ name: String) -> FrontContext? {
        guard let source else { return nil }
        let context = FrontContext(app: name, source: source)
        return context.isEmpty ? nil : context
    }
}
