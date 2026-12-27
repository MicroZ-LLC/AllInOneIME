import Foundation

public protocol SymbolicHotkeyDomain: Sendable {
    func copy() -> Any?
    func set(_ value: [String: Any]) throws
}

public struct PreferencesSymbolicHotkeyDomain: SymbolicHotkeyDomain {
    static let domain = "com.apple.symbolichotkeys"
    static let key = "AppleSymbolicHotKeys"

    public struct NotSaved: Error {}

    public init() {}

    public func copy() -> Any? {
        CFPreferencesCopyAppValue(Self.key as CFString, Self.domain as CFString)
    }

    public func set(_ value: [String: Any]) throws {
        let before = CFPreferencesCopyAppValue(Self.key as CFString, Self.domain as CFString)
        CFPreferencesSetAppValue(Self.key as CFString, value as CFDictionary, Self.domain as CFString)
        guard CFPreferencesAppSynchronize(Self.domain as CFString) else {
            CFPreferencesSetAppValue(Self.key as CFString, before, Self.domain as CFString)
            throw NotSaved()
        }
    }
}

public struct SystemSymbolicHotkeyWriter: SymbolicHotkeyWriter {
    static let activateSettings = "/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings"
    static let timeout: TimeInterval = 10

    public struct ActivationFailed: Error {}
    public struct Unreadable: Error {}

    private let domain: any SymbolicHotkeyDomain
    private let activation: @Sendable () throws -> Void

    public init(
        domain: any SymbolicHotkeyDomain = PreferencesSymbolicHotkeyDomain(),
        activate: @escaping @Sendable () throws -> Void = SystemSymbolicHotkeyWriter.runActivateSettings
    ) {
        self.domain = domain
        activation = activate
    }

    public static func allHotkeys() -> [String: Any] {
        PreferencesSymbolicHotkeyDomain().copy() as? [String: Any] ?? [:]
    }

    private func readAll() throws -> [String: Any] {
        guard let all = domain.copy() as? [String: Any], !all.isEmpty else { throw Unreadable() }
        return all
    }

    public func entry(id: Int) throws -> Data? {
        guard let entry = try readAll()[String(id)] else { return nil }
        return try PropertyListSerialization.data(fromPropertyList: entry, format: .xml, options: 0)
    }

    public func write(_ entry: Data?, id: Int) throws {
        var all = try readAll()
        if let entry {
            all[String(id)] = try PropertyListSerialization.propertyList(from: entry, options: [], format: nil)
        } else {
            all.removeValue(forKey: String(id))
        }
        try domain.set(all)
    }

    public func activate() throws {
        try activation()
    }

    public static func runActivateSettings() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: activateSettings)
        process.arguments = ["-u"]
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        // swiftlint:disable:next blocking_call - the magic chord's queue in the input method, or the main thread of the --disable command-line run
        guard finished.wait(timeout: .now() + timeout) == .success else {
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
