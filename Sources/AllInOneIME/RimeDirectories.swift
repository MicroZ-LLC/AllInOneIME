import AllInOneIMECore
import Foundation

/// Where level one keeps its data: the Chinese language pack's dictionaries and rime-ice's Lua scripts (its `lua/`,
/// since its 1.1.0), learned words per user, and the app's own Lua, linked into the pack's.
enum RimeDirectories {
    /// The self-test's data folder instead of the pack (`--rime-data`).
    static var override: URL?

    /// The installed Chinese pack's folder; nil until it is downloaded.
    static var shared: URL? {
        if let override { return override }
        let store = LanguagePackStore()
        return store.installed(.chinesePinyin) == nil ? nil : store.folder(.chinesePinyin)
    }
    /// The app's own Lua (`LanguagePackStore.appLua`: the shape codes' filter and the one of the candidates removed; no
    /// script of rime-ice's, which are the pack's), linked into the pack's `lua/` file by file (`LanguagePackStore.linkCode`).
    static var code: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("rime-lua")
    }
    /// The app's Zhuyin data (rime-bopomofo's schema and what it needs: `PinyinScheme.zhuyinData`), linked into the pack
    /// (`LanguagePackStore.linkData`); compiled only where Zhuyin is picked (the schema list).
    static var zhuyin: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("rime-zhuyin")
    }
    /// The app's Wubi data (rime-wubi's schema and dictionary: `PinyinScheme.wubiData`), linked into the pack
    /// (`LanguagePackStore.linkData`); compiled only where Wubi is picked (the schema list).
    static var wubi: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("rime-wubi")
    }
    /// The app's tables of shape codes (`ShapeCode.appTables`, in the folder `aux_code` in it), linked into the pack's
    /// `aux_code` file by file (`LanguagePackStore.linkData`), beside its own Cangjie table; their filter is with the
    /// scripts (`code`). Quick's data is the pack's own too (`PinyinScheme.quickData`): the app carries none.
    static var auxCode: URL? {
        Bundle.main.sharedSupportURL?.appendingPathComponent("rime-aux-code")
    }
    /// The app's OpenCC data for Traditional characters, copied into the user folder (`RimeService.prepareOpenCC`).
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
