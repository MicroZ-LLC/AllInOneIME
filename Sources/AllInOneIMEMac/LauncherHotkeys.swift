import AllInOneIMECore
import AppKit
import Foundation
import os

public struct LauncherHotkey: Equatable, Sendable {
    public var bundleID: String
    public var name: String
    public var keyCode: UInt16
    public var modifiers: Modifiers

    public init(bundleID: String, name: String, keyCode: UInt16, modifiers: Modifiers) {
        self.bundleID = bundleID
        self.name = name
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

public enum LauncherHotkeys {
    public static let raycastID = "com.raycast.macos"
    public static let alfredID = "com.runningwithcrayons.Alfred"

    public static func isLauncher(_ bundleID: String?) -> Bool { bundleID == raycastID || bundleID == alfredID }

    public static let running = OSAllocatedUnfairLock<@Sendable () -> [LauncherHotkey]>(initialState: {
        installed().filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.bundleID).isEmpty }
    })

    public static func runningUses(keyCode: Int64, flags: UInt64) -> Bool {
        let launchers = running.withLock { $0 }
        let modifiers = SymbolicHotkeys.eventFlags.filter { flags & UInt64($0.0) != 0 }.reduce(into: Modifiers()) { $0.formUnion($1.1) }
        return launchers().contains {
            Int64($0.keyCode) == keyCode
                && $0.modifiers.intersection(SymbolicHotkeys.kinds) == modifiers.intersection(SymbolicHotkeys.kinds)
        }
    }

    public static func raycast(_ value: String?) -> (keyCode: UInt16, modifiers: Modifiers)? {
        guard let parts = value?.split(separator: "-", omittingEmptySubsequences: false).map(String.init),
            parts.count >= 2, let code = UInt16(parts[parts.count - 1])
        else { return nil }
        var modifiers = Modifiers()
        for word in parts.dropLast() {
            switch word.lowercased() {
            case "command", "cmd": modifiers.insert(.command)
            case "option", "alt": modifiers.insert(.option)
            case "control", "ctrl": modifiers.insert(.control)
            case "shift": modifiers.insert(.shift)
            default: return nil
            }
        }
        return (code, modifiers)
    }

    public static func alfred(_ prefs: [String: Any]?) -> (keyCode: UInt16, modifiers: Modifiers)? {
        guard let prefs, let code = (prefs["key"] as? NSNumber)?.intValue, (0...0xFFFF).contains(code),
            let flags = (prefs["mod"] as? NSNumber)?.intValue
        else { return nil }
        let modifiers = SymbolicHotkeys.eventFlags.filter { flags & $0.0 != 0 }.reduce(into: Modifiers()) { $0.formUnion($1.1) }
        return (UInt16(code), modifiers)
    }

    public static func installed() -> [LauncherHotkey] {
        var found: [LauncherHotkey] = []
        if isInstalled(raycastID),
            let key = raycast(CFPreferencesCopyAppValue("raycastGlobalHotkey" as CFString, raycastID as CFString) as? String)
        {
            found.append(LauncherHotkey(bundleID: raycastID, name: "Raycast", keyCode: key.keyCode, modifiers: key.modifiers))
        }
        if isInstalled(alfredID), let key = alfred(alfredPreferences()) {
            found.append(LauncherHotkey(bundleID: alfredID, name: "Alfred", keyCode: key.keyCode, modifiers: key.modifiers))
        }
        return found
    }

    private static func isInstalled(_ bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }

    private static func alfredPreferences() -> [String: Any]? {
        let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Alfred")
        var folder = support.appendingPathComponent("Alfred.alfredpreferences")
        if let data = try? Data(contentsOf: support.appendingPathComponent("prefs.json")),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let current = json["current"] as? String
        {
            folder = URL(fileURLWithPath: (current as NSString).expandingTildeInPath)
        }
        let hotkey = folder.appendingPathComponent("preferences/local")
        guard let ids = try? FileManager.default.contentsOfDirectory(atPath: hotkey.path) else { return nil }
        for id in ids.sorted() {
            let file = hotkey.appendingPathComponent(id).appendingPathComponent("hotkey/prefs.plist")
            if let data = try? Data(contentsOf: file),
                let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
            {
                return plist
            }
        }
        return nil
    }
}
