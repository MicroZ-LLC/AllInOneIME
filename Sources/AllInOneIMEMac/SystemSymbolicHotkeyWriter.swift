import Foundation

public struct SystemSymbolicHotkeyWriter: SymbolicHotkeyWriter {
    static let domain = "com.apple.symbolichotkeys"
    static let key = "AppleSymbolicHotKeys"
    static let activateSettings = "/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings"
    static let timeout: TimeInterval = 10

    public struct ActivationFailed: Error {}

    public init() {}

    public static func allHotkeys() -> [String: Any] {
        CFPreferencesCopyAppValue(key as CFString, domain as CFString) as? [String: Any] ?? [:]
    }

    public func entry(id: Int) -> Data? {
        guard let entry = Self.allHotkeys()[String(id)] else { return nil }
        return try? PropertyListSerialization.data(fromPropertyList: entry, format: .xml, options: 0)
    }

    public func write(_ entry: Data?, id: Int) throws {
        var all = Self.allHotkeys()
        if let entry {
            all[String(id)] = try PropertyListSerialization.propertyList(from: entry, options: [], format: nil)
        } else {
            all.removeValue(forKey: String(id))
        }
        CFPreferencesSetAppValue(Self.key as CFString, all as CFDictionary, Self.domain as CFString)
        CFPreferencesAppSynchronize(Self.domain as CFString)
    }

    public func activate() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.activateSettings)
        process.arguments = ["-u"]
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        // swiftlint:disable:next blocking_call - the magic chord's queue in the input method, or the main thread of the --disable command-line run
        guard finished.wait(timeout: .now() + Self.timeout) == .success else {
            process.terminate()
            throw ActivationFailed()
        }
        guard process.terminationStatus == 0 else { throw ActivationFailed() }
    }
}

public struct UserDefaultsTurnedOffStore: TurnedOffStore {
    static let key = "magicChordTurnedOff"

    public init() {}

    public func load() -> [TurnedOffHotkey] {
        guard let data = UserDefaults.standard.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([TurnedOffHotkey].self, from: data)) ?? []
    }

    public func save(_ records: [TurnedOffHotkey]) {
        guard !records.isEmpty else { return UserDefaults.standard.removeObject(forKey: Self.key) }
        if let data = try? JSONEncoder().encode(records) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
