/// The switches of parts of the product kept in the code but turned off for now. Whatever belongs to one goes by its
/// switch here, on every platform (the session, the settings document Windows' Settings app draws, the Assistant, the
/// Mac's windows, doctor and self-test), so turning the switch on brings the part back whole.
public enum Features {
    /// Voice input (hold fn on the Mac to dictate), back on trial. With this off, holding the key starts nothing
    /// (`Composer.voiceEnabled` is false whatever the `voiceInput` setting says); no settings page, setting, hint,
    /// doctor check or Assistant text tells of it; the microphone and speech recognition are never asked for. The
    /// user's `voiceInput` setting is kept as it is (and synced) either way.
    public static var voiceInput: Bool { voiceInputInTests ?? voiceInputShipped }

    /// The switch itself: true, voice input is in what ships.
    static let voiceInputShipped = true

    /// `voiceInput` for one task (and the tasks it starts), the shipped switch left as it is: the tests of what
    /// ships with it off (`VoiceOffTests`: `Features.$voiceInputInTests.withValue(false) { … }`) and of dictation through
    /// the session. Internal: no shell can turn it on.
    @TaskLocal static var voiceInputInTests: Bool?

    /// The window in front (0.7.7), kept in the code for 0.7.8. With this off, a request typed after @ is never checked for
    /// a word that points at the window ("这个", "this page", "上面"), nothing of the window is read, no chip, "Reading…" or
    /// hint is shown, one @'s rows keep the order they had in 0.7.6 and the action key sends what is typed; Settings
    /// words the privacy switch (`agentPageContext`) as it was, for the Chrome page `@agent` and `@reply` take. Those two
    /// keep taking the page, its reply box's thread or pane only. Turning it on brings the whole feature back.
    public static var frontContext: Bool { frontContextInTests ?? frontContextShipped }

    /// The switch itself: false, the window in front is not in what ships.
    static let frontContextShipped = false

    /// `frontContext` for one task (and the tasks it starts), the shipped switch left as it is: the tests of the window in
    /// front (`Features.$frontContextInTests.withValue(true) { … }`) and of what ships with it off (`FrontContextOffTests`).
    /// Internal: no shell can turn it on.
    @TaskLocal static var frontContextInTests: Bool?
}

extension UIText {
    /// What Settings calls the privacy switch `agentPageContext`: with the window in front off, what it was in 0.7.6, the
    /// Chrome page `@agent` and `@reply` take along; on, the window in front too (`Features.frontContext`).
    public static var pageContextSwitch: String {
        Features.frontContext
            ? tr("@ 读眼前的窗口和 Chrome 的网页", "@ reads the window in front and the Chrome page")
            : tr("@agent 和 @reply 带上 Chrome 里的网页", "@agent and @reply take the Chrome page along")
    }
}
