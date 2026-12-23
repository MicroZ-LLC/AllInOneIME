import AllInOneIMECore
import AllInOneIMEMac
import AllInOneIMERime
import AppKit
import Carbon
import InputMethodKit

let usage = """
    AllInOneIME input method. Launched by macOS without arguments; developer commands:
      --register        register this bundle with Text Input Sources; once you have added it
                        (System Settings → Keyboard), keep it in your input sources
      --disable         disable, and remove it from your input sources
      --status          show registration, process and configuration status
      --settings        run as the input method and open the settings window
      --start           …and open the start once (a fresh install), else the settings window
      --selftest [DIR] [--rime-data DATA] [--typing-lag-only | --autocomplete-only | --settings-only |
                 --suggestions-only | --clipboard-only | --ai-commands-only]
                        drive the input controller (real Rime engine on DATA, else the installed
                        Chinese pack; live Bedrock call) with a fake text field; writes panel snapshots
                        to DIR (default /tmp/allinoneime-selftest); --typing-lag-only runs just the
                        offline window reuse, config cache and rapid pinyin checks; --autocomplete-only
                        just autocomplete's (a harness window, stand-in models, no AI requests);
                        --settings-only just the settings window's (stand-ins, no AI requests);
                        --suggestions-only just suggestions' (a stand-in for api.github.com, the
                        Electron harness where ALLINONEIME_ELECTRON_HARNESS names it; no AI requests);
                        --clipboard-only just clipboard history's (a history of its own, never the
                        clipboard's; the Electron harness as for suggestions); --ai-commands-only the AI commands' images.
                        The GitHub plugin and a coding pack: from ALLINONEIME_CORE_DIR, else the core's
                        checkout in ALLINONEIME_SOURCE_ROOT or this build's checkout; skipped only when
                        neither is set and that checkout isn't here (a named folder without them fails).
                        Exits 0 when every check ran and passed, 1 when one failed, 2 when none failed
                        but some were skipped or couldn't run (a locked screen ends it at once); the
                        last line is SELFTEST-RESULT {"passed":N,"failed":N,"skipped":N,"status":…}
      --install-pack ID [--library URL] [--key BASE64] [--packs-dir DIR]
                        download and install a language pack (zh-pinyin) as Settings does; plain http
                        is allowed to this Mac only, for a test server
      --adopt-pack DATA [VERSION]
                        install the Chinese pack from a Rime data folder (ThirdParty/rime-data, or an
                        older app's Contents/SharedSupport/rime) without downloading
      --version         print this bundle's version
      --check-update [--manifest-url URL] [--key BASE64]
                        check for a new version as Settings → About does (signed update-v2.json); plain
                        http is allowed to this Mac only, for a test server
      --install-update [--manifest-url URL] [--key BASE64] [--target-dir DIR] [--detach]
                        download, verify and install the update as About's Update button does; with
                        --target-dir, into DIR/Input Methods and DIR/Applications (a test install:
                        nothing is registered, the user's apps are left alone)
      --add-source URL [--path FOLDER] [--branch BRANCH] [--pin TAG-OR-COMMIT]
                        clone an extension source (ssh://, git@host:, https://, file://) with your
                        git, print what it holds and runs, and enable it (running this is the consent)
      --update-sources  fetch every extension source that isn't pinned, fast-forward it, print what changed
      --list-extensions list the extensions' commands (name, output, source or folder) and those left out
                        (these three also take --config FILE and --sources-dir DIR, for tests)
    """

func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

func option(_ name: String, in arguments: [String]) -> String? {
    arguments.firstIndex(of: name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
}

final class IMEAppDelegate: NSObject, NSApplicationDelegate {
    static let shared = IMEAppDelegate()

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainActor.assumeIsolated {
            if let shown = StartWindow.shownAt, Date().timeIntervalSince(shown) < 5 { return }
            UpdateController.shared.settingsReopened()
        }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        finishQuit {
            guard RimeService.endedBeforeExit else { _exit(0) }
            RunLoop.main.perform(inModes: [.common, .modalPanel]) { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        return .terminateLater
    }
}

private func finishQuit(_ completion: @escaping QuitCleanup.Job) {
    guard QuitCleanup.begin() else { return }
    QuitCleanup.run([
        { CommandRunner.stopAll() }, { sharedConverter.stopQuestionSessions() }, { RimeService.shutDownBeforeExit() },
        { _ = SessionServices.englishWordsWriter.drain(within: 0.5) }, { _ = ClipboardHistoryStore.drain(within: 0.5) }
    ], snapshot: {
        let stats = WeekStatsShared.given
        let save = SettingsWindow.shared.saveOnQuit()
        return [{ save?() }, { stats?.flushNow() }, ScriptTasks.shared.keepResults()]
    }, completion: completion)
}

private let terminationSignal: DispatchSourceSignal = {
    signal(SIGTERM, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: DispatchQueue(label: "AllInOneIME.terminate"))
    source.setEventHandler { finishQuit { _exit(0) } }
    return source
}()

func runServer(showSettings: Bool = false, showStart: Bool = false) -> Never {
    ExceptionLog.crashOnExceptions()
    let app = NSApplication.shared
    app.delegate = IMEAppDelegate.shared
    guard let name = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
          let server = IMKServer(name: name, bundleIdentifier: Bundle.main.bundleIdentifier)
    else {
        log.fault("could not start IMKServer (is the binary inside AllInOneIME.app?)")
        printError("could not start IMKServer; run from inside AllInOneIME.app")
        exit(1)
    }
    log.info("IMKServer started: \(name, privacy: .public)")
    terminationSignal.resume()
    RimeService.exitWaitLimit = 1
    MainActor.assumeIsolated { SessionServices.wireUI() }
    ShellEnvironment.warmUp()
    CommandNames.settle()
    MainActor.assumeIsolated { LearnedShared.moveInWhatWasLearnedBefore() }
    for key in ["sentenceMode", "aiEnabled"] { UserDefaults.standard.removeObject(forKey: key) }
    MainActor.assumeIsolated { AgentMonitor.shared.setUp(); FocusedField.trackOwnKeyWindow() }
    PageContextReader.releaseLeftOver()
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            FloatingPanel.shared.recordSavedNotes()
            MenuBarIcon.shared.apply(LiveConfig.current.menuBarIcon)
        }
    }
    MainActor.assumeIsolated { StartWindow.launched(start: showStart, settings: showSettings) }
    MainActor.assumeIsolated { ChineseStart.shared.beginAndLaunchPacks(started: showStart) }
    MainActor.assumeIsolated { InputSourceStatus.shared.start() }
    MainActor.assumeIsolated { UpdateController.shared.start() }
    if UpdateLocations.runningIsInstalled {
        IdentityFinish.system(say: { line in log.notice("\(line, privacy: .public)") }).start()
    }
    MainActor.assumeIsolated { ExtensionSourceController.shared.start() }
    LivePlugins.found = { plugins in MainActor.assumeIsolated { SuggestionsShared.pluginsFound(plugins) } }
    LiveExtensions.changed = { MainActor.assumeIsolated { AllInOneIMEInputController.activeController?.commandsChanged() } }
    LivePlugins.changed = { MainActor.assumeIsolated { AllInOneIMEInputController.activeController?.commandsChanged() } }
    LiveExtensions.prepare(LiveConfig.current)
    LivePlugins.prepare()
    MainActor.assumeIsolated { ScriptStatus.shared.prepare() }
    LiveConfig.parsedAnew = { SessionServices.englishWordsWriter.retry() }
    let retryEnglishWords = LiveConfig.parsedAnew
    LiveConfig.parsedAnew = {
        retryEnglishWords()
        WeekStatsShared.keepOwnCommands()
        sharedConverter.questionSessionsFollow(LiveConfig.current)
    }
    WeekStatsShared.keepOwnCommands()
    MainActor.assumeIsolated { TranslateModeShared.watchApps() }
    MainActor.assumeIsolated { QuestionHistoryStore.finishForgetAtLaunch(); ICloudSyncController.shared.start() }
    MainActor.assumeIsolated { ClipboardHistoryShared.start(settled: { LiveConfig.latest.settled }); MagicChordStatus.shared.recheckAtStart() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        MainActor.assumeIsolated { if !RimeService.shared.isStarted { LaunchWarmUp.run() } }
    }
    let localeChanged = NotificationCenter.default.addObserver(forName: NSLocale.currentLocaleDidChangeNotification, object: nil,
                                                               queue: .main) { _ in
        MainActor.assumeIsolated { RimeFuzzy.follow(LiveConfig.currentIfValid) }
    }
    withExtendedLifetime((server, localeChanged, HangLog.start())) { app.run() }
    exit(0)
}

func prepareDictionaries() {
    guard RimeDirectories.shared != nil else {
        print("dictionaries: no Chinese pack (English only; Chinese is added in Settings → Input with +)")
        return
    }
    let started = Date()
    MainActor.assumeIsolated { RimeStartup.start() }
    guard RimeService.shared.isStarted else {
        printError("could not start Rime")
        return
    }
    let ready = RimeService.shared.waitUntilReady(timeout: 120)
    print(ready
        ? String(format: "dictionaries: ready (%.1fs)", Date().timeIntervalSince(started))
        : "dictionaries: still deploying; the input method finishes it on first use")
}

func register() -> Int32 {
    let url = Bundle.main.bundleURL
    guard url.pathExtension == "app" else {
        printError("run --register from inside AllInOneIME.app")
        return 1
    }
    let status = InputSourceRegistrar.register(bundleURL: url)
    guard status == 0 else {
        printError("TISRegisterInputSource failed: \(status)")
        return 1
    }
    guard InputSourceRegistrar.waitForSource() != nil else {
        printError("registered, but input source \(InputSourceRegistrar.sourceID) did not appear")
        return 1
    }
    let enabled = InputSourceRegistrar.waitUntilEnabled(timeout: 2)
    if enabled {
        switch InputSourceRegistrar.updateUserList({ InputSourceList.adding(InputSourceRegistrar.bundleID, to: $0) }) {
        case .written: print("input list:  added to your input sources (Ctrl+Space reaches it now)")
        case .failed: printError("could not add it to your input sources (\(InputSourceList.domain))")
        case .unchanged: break
        }
    }
    prepareDictionaries()
    _ = printStatus()
    if !enabled {
        UIText.choice = (try? Config.load())?.uiLanguage
        print(tr("""

            macOS 需要你手动添加一次：
              系统设置 → 键盘 → 文字输入 › 输入法「编辑…」→ 左下角 + → 英语 → AllInOneIME → 添加
            之后用 Ctrl+Space 或 🌐 键切换到 AllInOneIME。
            """, """

            macOS needs you to add it once:
              System Settings → Keyboard → Text Input › Input Sources "Edit…" → + at the bottom left
              → English → AllInOneIME → Add
            Then switch to AllInOneIME with Ctrl+Space or the 🌐 key.
            """))
    }
    return 0
}

func disable() -> Int32 {
    var status: OSStatus = 0; _ = MagicChordSwitches.system.restore(keeping: nil)
    if let source = InputSourceRegistrar.source() {
        status = TISDisableInputSource(source)
        print(status == 0 ? "disabled \(InputSourceRegistrar.sourceID)" : "TISDisableInputSource failed: \(status)")
    } else {
        print("not registered")
    }
    switch InputSourceRegistrar.updateUserList({ InputSourceList.removing(InputSourceRegistrar.bundleID, from: $0) }) {
    case .written: print("removed from your input sources")
    case .failed: printError("could not remove it from your input sources (\(InputSourceList.domain))")
    case .unchanged: break
    }
    return status == 0 ? 0 : 1
}

func printStatus() -> Int32 {
    typealias R = InputSourceRegistrar
    print("version:     \(AppVersion.string)")
    print("bundle:      \(Bundle.main.bundlePath)")
    let others = NSWorkspace.shared.runningApplications.filter {
        $0.bundleIdentifier == Bundle.main.bundleIdentifier && $0.processIdentifier != getpid()
    }
    print("running:     \(others.isEmpty ? "no" : others.map { "pid \($0.processIdentifier)" }.joined(separator: ", "))")

    do {
        let config = try Config.load()
        print("config:      \(Config.defaultURL.path)")
        print("provider:    \(config.provider.displayName)")
        print("model:       \(config.settings(for: config.provider).model ?? "-")")
        if config.provider == .apple {
            print("apple model: \(AppleModel.system.availability.rawValue)")
        } else if config.provider != .bedrock {
            let source = APIKeys.source(config.provider).sent(by: config.provider, in: config)
            print("api key:     \(source == .none ? "✗ none" : "found")")
        } else {
            let status = AWSCredentialResolver.shared.status(profile: config.awsProfile)
            let region = config.region ?? status.region ?? "us-east-1"
            print("aws:         " + (status.isReady ? "profile \(config.awsProfile), region \(region), " : "✗ ") + status.line(chinese: false))
        }
    } catch {
        print("config:      ✗ \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
    }
    let store = LanguagePackStore()
    for pack in LanguagePack.catalog {
        let record = store.installed(pack)
        print("pack:        \(pack.id) \(record.map { "\($0.version) (\($0.source.rawValue))" } ?? "not installed") (\(store.folder(pack).path))")
    }
    print("rime:        librime \(RimeService.shared.version), data \(RimeDirectories.shared?.path ?? "none (English only)")")
    print("rime user:   \(RimeDirectories.user.path)")

    guard let source = R.source() else {
        print("registered:  no (\(R.sourceID))")
        return 1
    }
    print("registered:  yes (\(R.sourceID))")
    print("name:        \(R.string(source, kTISPropertyLocalizedName) ?? "?")")
    print("type:        \(R.string(source, kTISPropertyInputSourceType) ?? "?")")
    if let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages),
       let languages = Unmanaged<CFArray>.fromOpaque(pointer).takeUnretainedValue() as? [String] {
        print("languages:   \(languages.joined(separator: ", "))")
    }
    print("enabled:     \(R.bool(source, kTISPropertyInputSourceIsEnabled))")
    print("listed:      \(R.isInUserList) (in your input sources, which Ctrl+Space goes through)")
    print("selectable:  \(R.bool(source, kTISPropertyInputSourceIsSelectCapable))")
    print("selected:    \(R.bool(source, kTISPropertyInputSourceIsSelected))")
    print("current:     \(R.currentSourceID() ?? "?")")
    return 0
}

func installPack(_ arguments: [String]) -> Int32 {
    guard let id = arguments.first, let pack = LanguagePack.catalog.first(where: { $0.id == id }) else {
        printError("usage: --install-pack \(LanguagePack.catalog.map(\.id).joined(separator: "|")) [--library URL] [--key BASE64] [--packs-dir DIR]")
        return 2
    }
    var library = LanguagePackLibrary(allowsLocalHTTP: true)
    if let url = option("--library", in: arguments).flatMap(URL.init(string:)) { library = LanguagePackLibrary(baseURL: url, allowsLocalHTTP: true) }
    if let key = option("--key", in: arguments) {
        guard let raw = Data(base64Encoded: key) else { printError("--key: not base64"); return 2 }
        library.publicKey = raw
    }
    if let dir = option("--packs-dir", in: arguments) { library.store = LanguagePackStore(directory: URL(fileURLWithPath: dir)) }
    let started = Date()
    let outcome = ResultBox<LanguagePackRecord>()
    Task.detached { [library] in
        do {
            let record = try await library.install(pack) { share in
                FileHandle.standardError.write(Data(String(format: "\rdownloading %3.0f%%", share * 100).utf8))
            }
            outcome.set(.success(record))
        } catch {
            outcome.set(.failure(error))
        }
    }
    while outcome.get() == nil { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
    FileHandle.standardError.write(Data("\n".utf8))
    switch outcome.get()! {
    case let .success(record):
        print(String(format: "installed %@ %@ in %.1fs: %@", pack.id, record.version, Date().timeIntervalSince(started),
                     library.store.folder(pack).path))
        return 0
    case let .failure(error):
        printError("✗ \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
        return 1
    }
}

func adoptPack(_ arguments: [String]) -> Int32 {
    guard let path = arguments.first else {
        printError("usage: --adopt-pack DATA [VERSION]")
        return 2
    }
    do {
        let record = try LanguagePackStore().adopt(.chinesePinyin, from: URL(fileURLWithPath: path),
                                                   version: arguments.count > 1 ? arguments[1] : "0.0.0", withLua: true)
        print("pack:        \(LanguagePack.chinesePinyin.id) \(record.version) (\(record.source.rawValue))")
        return 0
    } catch {
        printError("✗ \((error as? LocalizedError)?.errorDescription ?? "\(error)")")
        return 1
    }
}

signal(SIGPIPE, SIG_IGN)

Platform.current = .mac

let arguments = Array(CommandLine.arguments.dropFirst())

if arguments.first == "--run-plugin" {
    guard let invocation = PluginHost.invocation(Array(arguments.dropFirst())) else { exit(2) }
    if let function = PluginHost.completionFunction(Array(arguments.dropFirst())) {
        exit(PluginHost.runCompletion(directory: invocation.directory, function: function))
    }
    exit(PluginHost.run(directory: invocation.directory, language: invocation.language, preferences: invocation.preferences))
}
if arguments.first == InlineCode.javaScriptHostOption {
    exit(InlineCode.runJavaScriptHost())
}

if arguments.first == "--version" {
    print(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? AppVersion.string)
    exit(0)
}

if arguments.first == "--keychain-probe" {
    exit(KeychainProbe.run(Array(arguments.dropFirst())))
}

switch arguments.first {
case "--register":
    exit(register())
case "--disable":
    exit(disable())
case "--status":
    exit(printStatus())
case "--selftest":
    if let index = arguments.firstIndex(of: "--rime-data"), arguments.indices.contains(index + 1) {
        RimeDirectories.override = URL(fileURLWithPath: arguments[index + 1])
    }
    let directory = URL(fileURLWithPath: arguments.count > 1 && !arguments[1].hasPrefix("--") ? arguments[1] : "/tmp/allinoneime-selftest")
    _ = ShellEnvironment.current
    _ = NSApplication.shared
    MainActor.assumeIsolated { SessionServices.wireUI() }
    exit(MainActor.assumeIsolated {
        SelfTest.run(snapshotDirectory: directory, typingLagOnly: arguments.contains("--typing-lag-only"),
                     autocompleteOnly: arguments.contains("--autocomplete-only"), settingsOnly: arguments.contains("--settings-only"),
                     suggestionsOnly: arguments.contains("--suggestions-only"), clipboardOnly: arguments.contains("--clipboard-only"), aiCommandsOnly: arguments.contains("--ai-commands-only"))
    })
case "--showcase":
    let directory = URL(fileURLWithPath: arguments.count > 1 ? arguments[1] : "/tmp/allinoneime-showcase")
    MainActor.assumeIsolated { PanelShowcase.run(output: directory, dark: arguments.contains("dark"), chinese: arguments.contains("zh"), options: arguments) }
case "--settings-image":
    let directory = URL(fileURLWithPath: arguments.count > 1 ? arguments[1] : "/tmp/allinoneime-settings")
    _ = ShellEnvironment.current
    MainActor.assumeIsolated { SettingsPageImages.run(output: directory, options: Array(arguments.dropFirst())) }
case "--week-stats-images":
    let directory = URL(fileURLWithPath: arguments.count > 1 ? arguments[1] : "/tmp/allinoneime-week-stats")
    MainActor.assumeIsolated { WeekStatsImages.run(output: directory) }
case "--page-context":
    guard let chrome = NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").first else {
        print("Google Chrome isn't running"); exit(1)
    }
    guard AXIsProcessTrusted() else { print("Accessibility isn't allowed for this process"); exit(1) }
    PageContextReader.wake(pid: chrome.processIdentifier)
    let mouse = NSEvent.mouseLocation, height = NSScreen.screens.first?.frame.height ?? 0
    let started = Date()
    guard let context = PageContextReader.read(pid: chrome.processIdentifier, pointer: CGPoint(x: mouse.x, y: height - mouse.y)) else {
        print("no page (or a password field)")
        PageContextReader.releaseThenExit(pid: chrome.processIdentifier, status: 1)
    }
    let prompt = context.prompt(request: arguments.count > 1 ? arguments[1] : "(what you typed)")
    print(prompt)
    FileHandle.standardError.write(Data(String(format: "\n— %d chars, %.0f ms\n", prompt.count, Date().timeIntervalSince(started) * 1000).utf8))
    PageContextReader.releaseThenExit(pid: chrome.processIdentifier, status: 0)
case "--install-pack":
    exit(installPack(Array(arguments.dropFirst())))
case "--adopt-pack":
    exit(adoptPack(Array(arguments.dropFirst())))
case "--check-update":
    exit(UpdateCommands.check(Array(arguments.dropFirst())))
case "--install-update":
    exit(UpdateCommands.install(Array(arguments.dropFirst())))
case "--add-source":
    exit(ExtensionSourceCommands.add(Array(arguments.dropFirst())))
case "--update-sources":
    exit(ExtensionSourceCommands.update(Array(arguments.dropFirst())))
case "--list-extensions":
    exit(ExtensionSourceCommands.list(Array(arguments.dropFirst())))
case "--apply-update":
    exit(UpdateHelper.run(Array(arguments.dropFirst())))
case "--settings":
    runServer(showSettings: true)
case "--start":
    runServer(showStart: true)
case "-h", "--help":
    print(usage)
    exit(0)
case let flag? where flag.hasPrefix("--"):
    printError("unknown option \(flag)\n\n\(usage)")
    exit(2)
default:
    runServer()
}
