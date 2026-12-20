import Foundation
import AllInOneIMECore

public enum ShellEnvironment {
    public static let fallbackPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

    static let loginTimeout: TimeInterval = 10

    static let loginReadTimeout = loginReadTimeout(ProcessInfo.processInfo.environment)

    static func loginReadTimeout(_ environment: [String: String]) -> TimeInterval {
        environment["ALLINONEIME_LOGIN_SHELL_TIMEOUT"].flatMap(TimeInterval.init).flatMap { $0 > 0 ? $0 : nil } ?? loginTimeout
    }

    public static let current: [String: String] = {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = login["PATH"] ?? fallbackPath
        return env
    }()

    public static func current(with names: [String]) -> [String: String] {
        var env = current
        for name in names where env[name]?.isEmpty != false {
            if let value = login[name] { env[name] = value }
        }
        return env
    }

    public static let login: [String: String] = {
        let values = loginValues(["PATH"] + Provider.allCases.flatMap(\.keyVariables)
                                 + ["SSH_AUTH_SOCK", "GIT_SSH_COMMAND"]
                                 + AWSEnvironment.variables + SessionAgent.environmentVariables,
                                 timeout: loginReadTimeout)
        readiness.markReady()
        return values
    }()

    public static let readiness = ShellReadiness { DispatchQueue.global(qos: .utility).async { _ = current } }

    public static func warmUp() { readiness.start() }

    public static var path: String {
        readiness.value(fallback: fallbackPath) { current["PATH"] ?? fallbackPath }
    }

    static func loginValues(_ names: [String], timeout: TimeInterval = loginTimeout) -> [String: String] {
        let shell = ProcessInfo.processInfo.environment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
        let marker = "__AllInOneIME_\(UUID().uuidString)__"
        let script = printScript(names: names, marker: marker)
        guard let gathered = try? ProcessOutput.gather(URL(fileURLWithPath: shell), ["-ilc", script], directory: CorePaths.home,
                                                       timeout: timeout, processes: FoundationProcessLauncher()) else { return [:] }
        var values: [String: String] = [:]
        let output = String(decoding: gathered.result.output, as: UTF8.self)
        for part in output.components(separatedBy: marker).dropFirst().dropLast() {
            guard let eq = part.firstIndex(of: "="), names.contains(String(part[..<eq])) else { continue }
            let value = String(part[part.index(after: eq)...])
            if !value.isEmpty { values[String(part[..<eq])] = value }
        }
        return values
    }

    static func printScript(names: [String], marker: String) -> String {
        names.map { "printf '\(marker)\($0)=%s' \"${\($0):-}\"" }.joined(separator: "; ") + "; printf '\(marker)'"
    }
}

public final class ShellReadiness: @unchecked Sendable {
    private let lock = NSLock()
    private var ready: Bool
    private var started = false
    private var waiting: [@MainActor @Sendable () -> Void] = []
    private let read: @Sendable () -> Void

    public init(ready: Bool = false, read: @escaping @Sendable () -> Void = {}) {
        self.ready = ready
        self.read = read
    }

    public var isReady: Bool { lock.withLock { ready } }

    public func start() {
        let starts = lock.withLock { () -> Bool in
            guard !ready, !started else { return false }
            started = true
            return true
        }
        if starts { read() }
    }

    public func markReady() {
        let actions = lock.withLock { () -> [@MainActor @Sendable () -> Void] in
            ready = true
            defer { waiting = [] }
            return waiting
        }
        guard !actions.isEmpty else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { for action in actions { action() } } }
    }

    public func whenReady(_ action: @escaping @MainActor @Sendable () -> Void) {
        let waits = lock.withLock { () -> Bool in
            guard !ready else { return false }
            waiting.append(action)
            return true
        }
        if waits {
            start()
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { action() } }
        }
    }

    public func value<Value>(onMainThread: Bool = Thread.isMainThread, fallback: Value, _ value: () -> Value) -> Value {
        guard onMainThread, !isReady else { return value() }
        start()
        return fallback
    }
}

public enum DeveloperTools {
    public static var folders: [String] {
        let chosen = try? FileManager.default.destinationOfSymbolicLink(atPath: "/var/db/xcode_select_link")
        return (chosen.map { [$0] } ?? []) + ["/Applications/Xcode.app/Contents/Developer", "/Library/Developer/CommandLineTools"]
    }

    public static func installed(in folders: [String]) -> Bool {
        folders.contains { folder in
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: folder + "/usr/bin", isDirectory: &isFolder) && isFolder.boolValue
        }
    }

    public static func isStandIn(_ url: URL, standIn: String = "/usr/bin/python3") -> Bool {
        var file = stat(), known = stat()
        guard stat(url.path, &file) == 0, stat(standIn, &known) == 0 else { return false }
        return file.st_dev == known.st_dev && file.st_ino == known.st_ino
    }
}

extension CommandRunner {
    public static func isInstalled(_ program: String, path: String?, developerFolders: [String]) -> Bool {
        guard let url = resolve(program, path: path) else { return false }
        return MacProcessLauncher(developerFolders: { developerFolders }).isRunnable(url)
    }
}
