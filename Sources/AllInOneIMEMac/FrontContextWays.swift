import AllInOneIMECore

/// What the reader of the window in front gives once the app's own way has read (`FrontContextReader.read`: a chat's
/// conversation, a page, Finder's files): what that way read, else the window's text, read only then. Never a chat
/// app's window: it holds other conversations (a sidebar's names and previews, a list of chats), so where the
/// conversation of the field's pane can't be read (the field refused, nothing above it in its pane, too little to look
/// like a conversation), nothing is (0.7.7, revision 7). Nor a page's around a message box: with the caret in one, only
/// its thread or pane goes, and where that shows nothing, nothing does (`PageContext.scoped`): the window's text would
/// be the whole page, its other panes too (0.7.7, the page scope's second review).
public enum FrontContextWays {
    /// What is read of the window in front of `app` (its bundle id), named `name`: `read` (what the app's way read), else
    /// `window()` but in a chat app (`AppClass.chat`) or for a page read around a message box. The focus may have
    /// changed while reading the page, so ask again before falling back to the window.
    public static func context(app: String, name: String, read: FrontContext.Source?,
                               mayReadWindow: () -> Bool = { true },
                               window: () -> FrontContext.Source?) -> FrontContext? {
        if let context = nonEmpty(read, name) { return context }
        if case let .page(page)? = read, page.scoped { return nil }
        guard AppClass(app: app) != .chat, mayReadWindow() else { return nil }
        return nonEmpty(window(), name)
    }

    private static func nonEmpty(_ source: FrontContext.Source?, _ name: String) -> FrontContext? {
        guard let source else { return nil }
        let context = FrontContext(app: name, source: source)
        return context.isEmpty ? nil : context
    }
}
