import AllInOneIMECore
import AllInOneIMEMac
import Carbon
import Foundation
import Security

enum Installer {
    static func settingsAppArguments(fresh: Bool) -> [String] { fresh ? ["--start"] : [] }

    static func installedDetails(trigger: String, chord: KeyShortcut? = nil) -> String {
        if let chord {
            let key = MagicChord.name(chord, language: UIText.language)
            return tr("按 Ctrl+空格 切换到它。在任意输入框按 \(key)，后面想说什么就打什么，再从列出的事里选一个，回车执行。第一次用时登录 AllInOneIME 云（每天 200 次免费）；在支持 Apple 智能的 Mac 上也可以用它，不用账号。",
                      "Press Ctrl+Space to switch to it. In any text field, press \(key), then type whatever you want, and pick what to do from the list; Return does it. The first time, sign in to AllInOneIME Cloud (200 free requests a day); or, on a Mac with Apple Intelligence, use it with no account.")
        }
        return UIText.triggered(tr("按 Ctrl+空格 切换到它。在任意输入框的行首打 @，后面想说什么就打什么，再从列出的事里选一个，回车执行。第一次用时登录 AllInOneIME 云（每天 200 次免费）；在支持 Apple 智能的 Mac 上也可以用它，不用账号。",
                            "Press Ctrl+Space to switch to it. At the start of a line in any text field, type @, then whatever you want, and pick what to do from the list; Return does it. The first time, sign in to AllInOneIME Cloud (200 free requests a day); or, on a Mac with Apple Intelligence, use it with no account."),
                         trigger: trigger)
    }

    static func updatedDetails(trigger: String, chord: KeyShortcut? = nil) -> String {
        if let chord {
            let key = MagicChord.name(chord, language: UIText.language)
            return tr("按 Ctrl+空格 切换到它。在任意输入框按 \(key)，后面想说什么就打什么，再从列出的事里选一个，回车执行。",
                      "Press Ctrl+Space to switch to it. In any text field, press \(key), then type whatever you want, and pick what to do from the list; Return does it.")
        }
        return UIText.triggered(tr("按 Ctrl+空格 切换到它。在任意输入框的行首打 @，后面想说什么就打什么，再从列出的事里选一个，回车执行。",
                                   "Press Ctrl+Space to switch to it. At the start of a line in any text field, type @, then whatever you want, and pick what to do from the list; Return does it."),
                                trigger: trigger)
    }

    static var addInStart: String {
        tr("""
           还差一步：把 AllInOneIME 添加到输入法列表，新的输入法只能由你自己添加：
           系统设置 → 键盘 → 文字输入 › 输入法「编辑…」→ 左下角 + → 英语 → AllInOneIME → 添加
           也可以点「开始使用」：它会带你去那里，加好以后自己往下走。
           """,
           """
           One more step: add AllInOneIME to your input sources; only you can add a new one:
           System Settings → Keyboard → Text Input → Input Sources → Edit… → + (bottom left) → English → AllInOneIME → Add
           Or click Get Started: it takes you there, and goes on by itself once it's added.
           """)
    }

    static let bundleID = Updater.bundleID
    static let settingsBundleID = Updater.settingsBundleID
    static let processNames = ["AllInOneIME"]
    static let lsregister =
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let inputMethods = home.appendingPathComponent("Library/Input Methods", isDirectory: true)
    static let applications = home.appendingPathComponent("Applications", isDirectory: true)
    static var installedInputMethod: URL? { Updater.installedInputMethod(in: inputMethods) }
    static let earlierInputMethod = inputMethods.appendingPathComponent(Updater.inputMethodName)
    static var inputMethod: URL { installedInputMethod ?? inputMethods.appendingPathComponent(Updater.installedInputMethodName) }
    static let settingsApp = applications.appendingPathComponent("AllInOneIME Settings.app")
    static func executable(of app: URL) -> URL { app.appendingPathComponent("Contents/MacOS/AllInOneIME") }
    static var isInstalled: Bool { installedInputMethod != nil || exists(earlierInputMethod) }
    static let result = home.appendingPathComponent("Library/Application Support/AllInOneIME/Updates.noindex/result.json")

    static var payload: URL? { Bundle.main.url(forResource: "Payload", withExtension: "zip") }

    static let version = AppVersion.string

    static func installedVersion() -> String? {
        let app = installedInputMethod ?? earlierInputMethod
        return NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }

    static func installedIdentity() -> SystemIdentity.Installed {
        if let app = installedInputMethod {
            return SystemIdentity.installed(info: NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")) as? [String: Any] ?? [:]) { nil }
        }
        let info = NSDictionary(contentsOf: earlierInputMethod.appendingPathComponent("Contents/Info.plist")) as? [String: Any]
        return SystemIdentity.installed(info: exists(earlierInputMethod) ? info ?? [:] : nil) {
            guard let answer = try? run(executable(of: earlierInputMethod).path, ["--migrate-identity", "--check"], timeout: 30),
                  answer.status == 0 else { return nil }
            return answer.output
        }
    }

    static func exists(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil
    }

    static func isFolder(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType == .typeDirectory
    }

    enum Failure: LocalizedError {
        case payloadMissing
        case unpack(String)
        case signature(String, OSStatus)
        case register(Int32, String)
        case launch(String)
        case notRestored(String, folder: String)
        case moveFailed(String)
        case anotherIdentity(String?)

        var errorDescription: String? {
            switch self {
            case .payloadMissing:
                return tr("安装程序不完整，请从 Releases 重新下载。",
                          "The installer is incomplete. Please download it again from Releases.")
            case let .unpack(output):
                return tr("解压失败：", "Couldn't unpack the apps: ") + output
            case let .signature(name, status):
                return tr("\(name) 的签名不对（\(status)），下载的文件可能已损坏或被改过，请从 Releases 重新下载。",
                          "The code signature of \(name) doesn't check out (\(status)); the download may be damaged or altered. Please download it again from Releases.")
            case let .register(status, output):
                return tr("注册输入法失败（退出码 \(status)）：", "Registering the input method failed (exit status \(status)):")
                    + "\n\n" + output
            case let .launch(output):
                return tr("新的输入法启动不了，所以没有装上（原来的保持不变）。请从 Releases 重新下载。",
                          "The new input method doesn't start, so it wasn't installed (what was there before is as it was). Please download it again from Releases.")
                    + (output.isEmpty ? "" : "\n\n" + output)
            case let .notRestored(reason, folder):
                return tr("安装失败（\(reason)），原来的 App 也没能放回原处，现在在：\(folder)",
                          "Installing failed (\(reason)), and the previous apps couldn't be put back; they're in: \(folder)")
            case let .moveFailed(output):
                return tr("已安装的 AllInOneIME 没能换到新的系统身份，所以没有安装，原来的保持不变：",
                          "The installed AllInOneIME couldn't move to its new system identity, so nothing was installed; it's as it was:")
                    + (output.isEmpty ? "" : "\n\n" + output)
            case let .anotherIdentity(version):
                let installed = version.map { " \($0)" } ?? ""
                return tr("已安装的 AllInOneIME\(installed) 没法把保存的 API 密钥带到这个版本。请先更新它（AllInOneIME 设置 →「关于」→「更新」），或者用 --install-anyway 照样安装（之后要重新输入 API 密钥）。",
                          "The installed AllInOneIME\(installed) can't carry its saved API keys over to this version. Update it first (AllInOneIME Settings → About → Update), or install anyway with --install-anyway (then enter the API keys again).")
            }
        }
    }

    static func install(anyway: Bool = false, step: (String) -> Void = { _ in }) throws -> String {
        guard let payload else { throw Failure.payloadMissing }
        let manager = FileManager.default
        try manager.createDirectory(at: inputMethods, withIntermediateDirectories: true)
        try manager.createDirectory(at: applications, withIntermediateDirectories: true)
        let staging = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                      appropriateFor: inputMethods, create: true)
        var keepStaging = false
        defer { if !keepStaging { try? manager.removeItem(at: staging) } }

        step(tr("正在解压…", "Unpacking…"))
        let unzip = try run("/usr/bin/ditto", ["-x", "-k", "--noqtn", payload.path, staging.path])
        guard unzip.status == 0 else { throw Failure.unpack(unzip.output) }
        let destination = inputMethod
        let incoming = [(app: staging.appendingPathComponent(Updater.inputMethodName), to: destination, id: bundleID),
                        (app: staging.appendingPathComponent(settingsApp.lastPathComponent), to: settingsApp, id: settingsBundleID)]
        for item in incoming {
            guard isFolder(item.app) else { throw Failure.payloadMissing }
            removeQuarantine(item.app)
            try checkSignature(item.app, identifier: item.id)
        }

        let installed = installedIdentity()
        let from = installedVersion()
        var replacedSource: String?
        switch installed {
        case .none, .this:
            break
        case .movable:
            step(tr("正在搬设置和密钥…", "Moving your settings and keys…"))
            let moved = try run(executable(of: earlierInputMethod).path, ["--migrate-identity", incoming[0].app.path], timeout: 600)
            guard moved.status == 0, installedIdentity() == .this, let app = installedInputMethod else { throw Failure.moveFailed(moved.output) }
            return try finishInstall(app, from: from, moved: true, step: step)
        case let .tooOld(version):
            guard anyway else { throw Failure.anotherIdentity(version) }
            let info = NSDictionary(contentsOf: earlierInputMethod.appendingPathComponent("Contents/Info.plist"))
            replacedSource = info?["TISInputSourceID"] as? String ?? info?["CFBundleIdentifier"] as? String
        }

        step(tr("正在安装…", "Installing…"))
        stopInputMethod()
        let swap: BundleSwap
        do {
            swap = try BundleSwap.perform(placing: incoming.map { ($0.app, $0.to) },
                                          replacing: [destination, settingsApp] + (replacedSource != nil ? [earlierInputMethod] : []),
                                          aside: staging.appendingPathComponent("previous", isDirectory: true))
        } catch let BundleSwap.Failure.notRestored(reason, folder) {
            keepStaging = true
            throw Failure.notRestored(reason, folder: folder)
        }
        adoptChinesePack(from: swap.movedAside.map(\.to))
        let started = try? run(executable(of: destination).path, ["--version"], timeout: 30)
        guard let started, started.status == 0, started.output == version else {
            let output = started.map { "\($0.status): \($0.output.prefix(200))" } ?? ""
            do {
                try swap.rollBack(reason: "the new input method doesn't start (\(output))")
            } catch let BundleSwap.Failure.notRestored(reason, folder) {
                keepStaging = true
                throw Failure.notRestored(reason, folder: folder)
            }
            throw Failure.launch(output)
        }
        if replacedSource != nil { _ = try? run(lsregister, ["-u"] + swap.movedAside.map(\.to.path)) }
        swap.commit()
        stopInputMethod()
        let output = try finishInstall(destination, from: replacedSource == nil ? nil : from, moved: false, step: step)
        if let replacedSource {
            let removed = onMain { disableInputSource(replacedSource) }
            return [output, removed].filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return output
    }

    static func finishInstall(_ app: URL, from: String?, moved: Bool, step: (String) -> Void) throws -> String {
        _ = try? run(lsregister, ["-f", app.path, settingsApp.path])
        step(tr("正在注册输入法、部署词库…", "Registering the input method and deploying the dictionaries…"))
        let register = try run(executable(of: app).path, ["--register"])
        guard register.status == 0 else { throw Failure.register(register.status, register.output) }
        if moved || from != nil {
            do {
                try UpdateResult(from: from ?? "?", to: version, ok: true).write(to: result)
            } catch {
                NSLog("AllInOneIME installer: could not write %@: %@", result.path, String(describing: error))
            }
        }
        return register.output
    }

    static func adoptChinesePack(from previous: [URL]) {
        let store = LanguagePackStore()
        let rimeUser = home.appendingPathComponent("Library/Application Support/AllInOneIME/Rime", isDirectory: true)
        guard store.installed(.chinesePinyin) == nil,
              LanguagePackMigration.wantsChinese(rimeUserFolder: rimeUser) else { return }
        for app in previous {
            let data = app.appendingPathComponent("Contents/SharedSupport/rime", isDirectory: true)
            guard isFolder(data) else { continue }
            do {
                try store.adopt(.chinesePinyin, from: data, version: "1.0.0")
                return
            } catch {
                NSLog("AllInOneIME installer: could not keep the Chinese data: %@", String(describing: error))
            }
        }
    }

    static func uninstall() throws -> String {
        var output = ""
        var disabled = false
        let executable = executable(of: installedInputMethod ?? earlierInputMethod)
        if FileManager.default.isExecutableFile(atPath: executable.path),
           let result = try? run(executable.path, ["--disable"]) {
            output = result.output
            disabled = result.status == 0
        }
        if !disabled {
            let here = onMain { disableInputSource() }
            output = [output, here].filter { !$0.isEmpty }.joined(separator: "\n")
        }
        stopInputMethod()
        let copies = ((try? FileManager.default.contentsOfDirectory(at: inputMethods, includingPropertiesForKeys: nil)) ?? []).filter { app in
            NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleIdentifier"] as? String == bundleID
        }
        let apps = (copies + [earlierInputMethod, settingsApp]).filter(exists).reduce(into: [URL]()) { list, app in
            if !list.contains(app) { list.append(app) }
        }
        if !apps.isEmpty { _ = try? run(lsregister, ["-u"] + apps.map(\.path)) }
        for app in apps { try FileManager.default.removeItem(at: app) }
        return output
    }

    static func inputSources(_ id: String = bundleID) -> [TISInputSource] {
        let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
        return TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] ?? []
    }

    static func userList() -> [[String: Any]]? {
        let domain = InputSourceList.domain as CFString
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesCopyValue(InputSourceList.key as CFString, domain,
                                      kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [[String: Any]]
    }

    static func inputSourceState() -> (enabled: Bool, listed: Bool) {
        let enabled = inputSources().contains { source in
            guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsEnabled) else { return false }
            return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(pointer).takeUnretainedValue())
        }
        return (enabled, InputSourceList.isListed(bundleID, in: userList(), or: InputSourceList.thirdParty()))
    }

    static func disableInputSource(_ id: String = bundleID) -> String {
        var lines = inputSources(id).map { source in
            let status = TISDisableInputSource(source)
            return status == 0 ? "disabled \(id)" : "TISDisableInputSource failed: \(status)"
        }
        if let updated = InputSourceList.removing(id, from: userList()) {
            let domain = InputSourceList.domain as CFString
            CFPreferencesSetValue(InputSourceList.key as CFString, updated as CFArray, domain,
                                  kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            if CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) {
                DistributedNotificationCenter.default().postNotificationName(
                    Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
                    object: nil, userInfo: nil, deliverImmediately: true)
                lines.append("removed from your input sources")
            } else {
                lines.append("could not remove it from your input sources (\(InputSourceList.domain))")
            }
        }
        return lines.joined(separator: "\n")
    }

    static func onMain<T>(_ work: () -> T) -> T {
        Thread.isMainThread ? work() : DispatchQueue.main.sync(execute: work)
    }

    static func removeQuarantine(_ app: URL) { CodeSignature.removeQuarantine(app) }

    static func checkSignature(_ app: URL, identifier: String) throws {
        do {
            try CodeSignature.check(app, identifier: identifier, team: CodeSignature.ownTeamID)
        } catch let failure as CodeSignature.Failure {
            throw Failure.signature(failure.app, failure.status)
        }
    }

    static let uid = String(getuid())

    static func inputMethodPIDs() -> [pid_t] {
        processNames.flatMap { name -> [pid_t] in
            guard let result = try? run("/usr/bin/pgrep", ["-x", "-U", uid, name]), result.status == 0 else { return [] }
            return result.output.split(whereSeparator: \.isNewline).compactMap { pid_t($0) }
        }
    }

    static func stopInputMethod() {
        let pids = inputMethodPIDs()
        for pid in pids { kill(pid, SIGTERM) }
        let deadline = Date().addingTimeInterval(2)
        while pids.contains(where: { kill($0, 0) == 0 }), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        let left = Set(inputMethodPIDs())
        for pid in pids where left.contains(pid) { kill(pid, SIGKILL) }
    }

    struct ProcessResult {
        var status: Int32
        var output: String
    }

    static let toolTimeout: TimeInterval = 600

    static func run(_ path: String, _ arguments: [String], timeout: TimeInterval? = nil) throws -> ProcessResult {
        let seconds = timeout ?? toolTimeout
        let result: ProcessOutput.Result
        do {
            result = try ProcessOutput.run(URL(fileURLWithPath: path), arguments, timeout: seconds)
        } catch is ProcessOutput.TimedOut {
            return ProcessResult(status: -1, output: "timed out after \(Int(seconds)) s")
        }
        let output = String(decoding: result.output + result.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return ProcessResult(status: result.status, output: output)
    }
}
