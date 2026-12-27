import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import AppKit
import Carbon
import EventKit

@MainActor
enum DoctorSession {
    static var probe: (_ told: @escaping @MainActor (Doctor.Facts) -> Void) async -> Doctor.Facts = { await liveFacts(told: $0) }
    static var service = DoctorService()
    static var connectionTimeout: TimeInterval = 12

    private enum Part: Sendable {
        case config(
            data: Data?, config: Result<Config, Error>, keySaved: [Provider: Bool], awsProfile: Result<String, Error>?,
            awsStatus: AWSProfileStatus?)
        case permissions(automation: [String: Doctor.Facts.Permission], reminders: EKAuthorizationStatus)
        case plugins(errors: [String])
        case logs(errors: [String])
    }

    static func liveFacts(told: @escaping @MainActor (Doctor.Facts) -> Void = { _ in }) async -> Doctor.Facts {
        var facts = Doctor.Facts()
        facts.unchecked = Set(Doctor.Area.allCases).subtracting([.connection])
        typealias R = InputSourceRegistrar
        if let source = R.source() {
            facts.inputMethod.enabled = R.bool(source, kTISPropertyInputSourceIsEnabled)
            facts.inputMethod.selectable = R.bool(source, kTISPropertyInputSourceIsSelectCapable)
            facts.inputMethod.selected = R.bool(source, kTISPropertyInputSourceIsSelected)
            facts.inputMethod.listed = R.isInUserList
        } else {
            facts.inputMethod.registered = false
        }
        facts.apple = AppleModel.system.availability
        facts.accessibility = AXIsProcessTrusted() ? .granted : .denied
        if Features.voiceInput { voice(&facts) }
        facts.secureInput = SecureInput.isOn ? SecureInput.ownerDescription() : nil
        facts.iCloudSync = ICloudSyncController.shared.facts
        facts.unchecked.subtract([.inputMethod, .secureInput, .iCloudSync])
        told(facts)
        let url = AIConfigSession.url, logs = RimeDirectories.logs, lookup = AIConfigSession.keySource
        let rimeUser = RimeDirectories.user, lunarDatabase = RimeDirectories.user.appendingPathComponent("lua/lunar.db")
        var pluginsIn = false
        await withTaskGroup(of: Part.self) { group in
            group.addTask(priority: .userInitiated) {
                // swiftlint:disable:next main_actor_blocking_call - a task group's child: off the main thread
                let data = try? Data(contentsOf: url)
                let config = Result { try Config.load(from: url) }
                let keyed = AIConfigSession.providersWithKey(lookup, config: (try? config.get()) ?? .default)
                var keys: [Provider: Bool] = [:]
                for provider in Provider.allCases where provider != .bedrock && provider != .apple {
                    keys[provider] = keyed.contains(provider)
                }
                var profile: Result<String, Error>?
                var awsStatus: AWSProfileStatus?
                if case let .success(loaded) = config, loaded.provider == .bedrock {
                    let status = AWSCredentialResolver.shared.status(profile: loaded.awsProfile)
                    awsStatus = status
                    profile =
                        status.isReady
                        ? .success(status.region ?? "us-east-1")
                        : .failure(status.problem ?? AWSCredentialError.profileNotFound(status.profile))
                }
                return .config(data: data, config: config, keySaved: keys, awsProfile: profile, awsStatus: awsStatus)
            }
            group.addTask(priority: .userInitiated) {
                .permissions(automation: automation(), reminders: EKEventStore.authorizationStatus(for: .reminder))
            }
            group.addTask(priority: .userInitiated) {
                .plugins(errors: PluginStore.load().skipped.prefix(5).map { "\($0.folder): \($0.reason)" })
            }
            group.addTask(priority: .userInitiated) {
                let config = (try? Config.load(from: url)) ?? .default
                return .logs(errors: recentLogErrors(in: logs, lunarDatabase: lunarDatabase, openCC: openCC(config, rimeUser: rimeUser)))
            }
            for await part in group {
                switch part {
                case let .config(data, config, keySaved, awsProfile, awsStatus):
                    facts.configData = data
                    switch config {
                    case let .success(config): facts.config = config
                    case let .failure(error): facts.configError = UIText.describe(error)
                    }
                    facts.keySaved = keySaved
                    facts.awsProfile = awsProfile.map { $0.mapError { Doctor.ProbeError(UIText.describe($0)) } }
                    facts.awsStatus = awsStatus
                    here(&facts, config: facts.config ?? .default)
                    facts.unchecked.subtract([.config, .provider, .appleIntelligence, .languagePacks, .updates])
                    if pluginsIn { facts.unchecked.remove(.extensions) }
                case let .permissions(automation, reminders):
                    facts.automation = automation
                    switch reminders {
                    case .fullAccess, .writeOnly: facts.automation["Reminders"] = .granted
                    case .denied, .restricted: facts.automation["Reminders"] = .denied
                    default: break
                    }
                    facts.unchecked.remove(.permissions)
                case let .plugins(errors):
                    facts.pluginErrors = errors
                    pluginsIn = true
                    if !facts.unchecked.contains(.config) { facts.unchecked.remove(.extensions) }
                case let .logs(errors):
                    facts.recentErrors = errors
                    facts.unchecked.remove(.recentErrors)
                }
                told(facts)
            }
        }
        return facts
    }

    private static func voice(_ facts: inout Doctor.Facts) {
        switch VoiceInput.microphoneAccess {
        case .granted: facts.microphone = .granted
        case .denied: facts.microphone = .denied
        case .notDetermined: facts.microphone = .notDetermined
        }
        facts.fnKey = VoiceInput.fnKeyAction
    }

    private static func here(_ facts: inout Doctor.Facts, config: Config) {
        let packs = LanguagePackManager.shared
        for language in config.inputLanguages {
            guard let pack = LanguagePack.for(language) else { continue }
            var state: Doctor.Facts.Pack
            switch packs.state(pack) {
            case .installed:
                let folder = packs.store.folder(pack)
                let whole = pack.requiredFiles.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
                state = packs.isInstalled(pack) && (whole || RimeDirectories.override != nil) ? .installed : .damaged
            case .downloading: state = .downloading
            case .notInstalled, .failed: state = packs.isInstalled(pack) ? .installed : .missing
            }
            if state == .installed, RimeDirectories.override == nil { state = .of(pack, in: packs.store, for: config) }
            facts.packs[language] = state
        }
        facts.skippedExtensions = LiveExtensions.current(config).skipped.prefix(10).map {
            $0.file.lastPathComponent + ": " + UIText.describe($0.problem, file: $0.file)
        }
        let updates = UpdateController.shared
        facts.updates.available = updates.available?.version
        facts.updates.checkEnabled = config.checkForUpdates
        if let result = updates.lastResult, !result.ok { facts.updates.lastError = result.error }
        if case let .failed(message, _) = updates.state { facts.updates.lastError = message }
    }

    nonisolated static func automation() -> [String: Doctor.Facts.Permission] {
        var out: [String: Doctor.Facts.Permission] = [:]
        for (name, id) in [("Notes", "com.apple.Notes"), ("Terminal", "com.apple.Terminal"), ("Messages", "com.apple.MobileSMS")] {
            let descriptor = NSAppleEventDescriptor(bundleIdentifier: id)
            let status = withExtendedLifetime(descriptor) { () -> OSStatus in
                guard let target = descriptor.aeDesc else { return OSStatus(procNotFound) }
                return AEDeterminePermissionToAutomateTarget(target, AEEventClass(typeWildCard), AEEventID(typeWildCard), false)
            }
            switch Int(status) {
            case Int(noErr): out[name] = .granted
            case -1743: out[name] = .denied
            case -1744: out[name] = .notDetermined
            default: break
            }
        }
        return out
    }

    nonisolated static func openCC(_ config: Config, rimeUser: URL) -> Doctor.OpenCCNow {
        let characters = config.typedChinese
        guard characters.isTraditional else { return .unused }
        return RimeService.providedOpenCC(userDataDir: rimeUser, for: characters).map { .provided(since: $0) } ?? .unknown
    }

    nonisolated static func recentLogErrors(in folder: URL, lunarDatabase: URL, openCC: Doctor.OpenCCNow = .unknown) -> [String] {
        let weekAgo = Date().addingTimeInterval(-7 * 86400)
        let files =
            ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.lastPathComponent == "update.log" || $0.lastPathComponent.contains(".ERROR.") }
            .filter {
                ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) > weekAgo
            }
        var lines: [String] = []
        for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            // swiftlint:disable:next main_actor_blocking_call - nonisolated, run by a task group's child: off the main thread
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            lines += text.split(separator: "\n").suffix(200).map(String.init)
        }
        return Doctor.summarizeLogLines(
            lines, lunarDatabaseAvailable: FileManager.default.fileExists(atPath: lunarDatabase.path),
            openCC: openCC)
    }

    static var perform: (AIConfig.Action) -> Void = { performLive($0) }

    private static var enabling: Task<Void, Never>?

    static func whenEnabled(_ then: @escaping @MainActor () -> Void) {
        guard let enabling else { return then() }
        Task { @MainActor in
            await enabling.value
            then()
        }
    }

    static func settle(moment: TimeInterval) async {
        await enabling?.value
        try? await Task.sleep(for: .seconds(moment))
    }

    static func performLive(_ action: AIConfig.Action) {
        switch action {
        case .resaveConfig:
            try? Doctor.removeRepeatedLanguages(at: AIConfigSession.url)
        case .enableInputMethod:
            typealias R = InputSourceRegistrar
            _ = R.register()
            let before = enabling
            enabling = Task { @MainActor in
                await before?.value
                if let source = await R.waitForSource(timeout: 2), !R.bool(source, kTISPropertyInputSourceIsEnabled) {
                    _ = TISEnableInputSource(source)
                }
                if await R.waitUntilEnabled(timeout: 2) { _ = R.updateUserList { InputSourceList.adding(R.bundleID, to: $0) } }
            }
        case let .openPrivacy(pane):
            NSWorkspace.shared.openWithoutWaiting(pane.url)
        case let .downloadPack(language):
            if let pack = LanguagePack.for(language) { LanguagePackManager.shared.download(pack) {} }
        case .openAppleIntelligenceSettings:
            NSWorkspace.shared.openWithoutWaiting(AppleModel.settingsURL)
        case .checkForUpdates:
            UpdateController.shared.check(userInitiated: true)
            SettingsWindow.shared.show(page: .about, activating: true)
        case let .copyCommand(command):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
        }
    }
}
