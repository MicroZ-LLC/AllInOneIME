import AllInOneIMECore
import AllInOneIMEMac
import Carbon
import Foundation

enum InputSourceRegistrar {
    static var sourceID: String {
        Bundle.main.object(forInfoDictionaryKey: "TISInputSourceID") as? String
            ?? "com.allinoneime.inputmethod.AllInOneIME"
    }

    static func register(bundleURL: URL = Bundle.main.bundleURL) -> OSStatus {
        TISRegisterInputSource(bundleURL as CFURL)
    }

    static func registerAfterRemovingStaleLists(bundleURL: URL) -> OSStatus {
        if let caches = AppInputSourceLists.userCaches { removeStaleLists(in: caches) }
        return register(bundleURL: bundleURL)
    }

    static func removeStaleLists(_ arguments: [String]) -> Int32 {
        guard let folder = arguments.first, arguments.count == 1 else {
            printError("--remove-stale-lists FOLDER")
            return 2
        }
        removeStaleLists(in: URL(fileURLWithPath: folder, isDirectory: true))
        return 0
    }

    private static func removeStaleLists(in caches: URL) {
        let cleanup = AppInputSourceLists.removeThoseWithout(sourceID, in: caches)
        let apps = Set(cleanup.removed.map { $0.deletingLastPathComponent() })
        print("app lists:   \(apps.count) from before this input method removed, \(cleanup.failed.count) not readable or removable")
    }

    static func source() -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: sourceID] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else {
            return nil
        }
        return list.first
    }

    static func waitForSource(timeout: TimeInterval = 5) -> TISInputSource? {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if let source = source() { return source }
            if Date() >= deadline { return nil }
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    @MainActor
    static func waitForSource(timeout: TimeInterval) async -> TISInputSource? {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if let source = source() { return source }
            if Date() >= deadline { return nil }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    static func bool(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(pointer).takeUnretainedValue())
    }

    static func waitUntilEnabled(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if let source = source(), bool(source, kTISPropertyInputSourceIsEnabled) { return true }
            if Date() >= deadline { return false }
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    @MainActor
    static func waitUntilEnabled(timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if let source = source(), bool(source, kTISPropertyInputSourceIsEnabled) { return true }
            if Date() >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    static func string(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }

    static func currentSourceID() -> String? {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return string(current, kTISPropertyInputSourceID)
    }

    static func select() -> Bool {
        guard let source = source() else { return false }
        return TISSelectInputSource(source) == noErr
    }

    static var bundleID: String { Bundle.main.bundleIdentifier ?? sourceID }

    static func userList() -> [[String: Any]]? {
        CFPreferencesCopyValue(InputSourceList.key as CFString, InputSourceList.domain as CFString,
                               kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [[String: Any]]
    }

    static var isInUserList: Bool {
        InputSourceList.isListed(bundleID, in: userList(), or: InputSourceList.thirdParty())
    }

    enum ListUpdate { case unchanged, written, failed }

    static func updateUserList(_ change: ([[String: Any]]?) -> [[String: Any]]?) -> ListUpdate {
        guard let updated = change(userList()) else { return .unchanged }
        let domain = InputSourceList.domain as CFString
        CFPreferencesSetValue(InputSourceList.key as CFString, updated as CFArray, domain,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else { return .failed }
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
            object: nil, userInfo: nil, deliverImmediately: true)
        return .written
    }
}
