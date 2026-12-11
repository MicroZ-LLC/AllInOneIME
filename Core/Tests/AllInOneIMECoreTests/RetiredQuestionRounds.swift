@testable import AllInOneIMECore

// 0.7.8 took away the round limit of an @question conversation (owner, 2026-12-10: "这个不限制轮数了"): the setting
// (`Config.questionRounds`), the composer's copy of it, its default (`QuestionChat.defaultRounds`) and the last round
// (`Composer.chatAtLimit`) are gone from the core; a config file holding the key still loads (`Config.retiredKeys`).
// The acceptance tests written before (Acceptance/, which only their author edits) still name them. These stand-ins,
// in the tests only, keep those files compiling with the limit gone: a setting nothing reads (its old default), never at
// a last round. So the tests that pin the limit fail as they should, and the others run. Remove them once those tests
// are updated.

extension Config {
    var questionRounds: Int {
        get { QuestionChat.defaultRounds }
        set { _ = newValue }  // read by nothing: there is no limit
    }
}

extension Composer {
    var questionRounds: Int {
        get { QuestionChat.defaultRounds }
        set { _ = newValue }  // read by nothing: there is no limit
    }

    /// Never: a conversation has no last round.
    var chatAtLimit: Bool { false }
}

extension QuestionChat {
    /// What the limit was by default before 0.7.8.
    static let defaultRounds = 5
}
