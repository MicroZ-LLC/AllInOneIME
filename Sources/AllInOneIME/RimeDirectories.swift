import AllInOneIMECore
import Foundation

enum RimeDirectories {
    static var override: URL?

    static var shared: URL? {
        if let override { return override }
        let store = LanguagePackStore()
        return store.installed(.chinesePinyin) == nil ? nil : store.folder(.chinesePinyin)
    }
    static var code: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("rime-lua")
    }
    static var zhuyin: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("rime-zhuyin")
    }
    static var wubi: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("rime-wubi")
    }
    static var auxCode: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("rime-aux-code")
    }
    static var openCC: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("opencc")
    }
    static var user: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/AllInOneIME/Rime")
    }
    static var logs: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/AllInOneIME")
    }
}
