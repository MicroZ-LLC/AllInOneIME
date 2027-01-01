import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension UpdateController {
    func makeAutomatic() -> AutomaticUpdater<UpdateStaging.Staged> {
        let automatic = AutomaticUpdater<UpdateStaging.Staged>(defaults: defaults) { [weak self] manifest in
            guard let self else { throw UpdateError.cancelled }
            return try await self.stageQuietly(manifest)
        }
        automatic.config = { LiveConfig.currentIfValid }
        automatic.now = { [weak self] in self?.now() ?? Date() }
        automatic.inPlace = { [weak self] in self?.updatesInPlace ?? false }
        automatic.offer = { [weak self] in self?.task == nil && LiveConfig.latest.settled ? self?.available : nil }
        automatic.quiet = { [weak self] in self?.quiet() }
        automatic.discard = { staged in
            let folder = staged.folder
            DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: folder) }
        }
        automatic.install = { [weak self] staged, manifest in
            guard let self else { throw UpdateError.cancelled }
            try self.installQuietly(staged, manifest)
        }
        return automatic
    }

    private func stageQuietly(_ manifest: UpdateManifest) async throws -> UpdateStaging.Staged {
        let (updater, locations) = (updater, locations)
        do {
            return try await UpdateStaging.stage(manifest, updater: updater, locations: locations) { _ in }
        } catch {
            log.error("automatic update failed: \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    private func installQuietly(_ staged: UpdateStaging.Staged, _ manifest: UpdateManifest) throws {
        do {
            try UpdateStaging.launchHelper(staged, executable: Bundle.main.executablePath ?? CommandLine.arguments[0],
                                           locations: locations, waitPID: getpid(), reopenSettings: false)
        } catch {
            log.error("automatic update failed: \(String(describing: error), privacy: .public)")
            throw error
        }
        state = .installing(manifest)
        log.notice("update \(manifest.version, privacy: .public) staged while quiet; quitting for the helper")
        NSApp.terminate(nil)
    }

    func automaticStarted(after result: UpdateResult?) {
        if let result, !result.ok, defaults.string(forKey: AutomaticUpdateKeys.installing) != result.to {
            automatic.failed(result.to, UpdateError.invalidApp(result.error ?? ""))
        }
        automatic.started(running: AppVersion.string)
    }

    func automaticNotice() -> String? {
        guard checksInBackground, !StartWindow.isOpen, let lastKey, ProcessInfo.processInfo.systemUptime - lastKey < 300,
              !SecureInput.isOn else { return nil }
        let told = defaults.object(forKey: AutomaticUpdateKeys.told) as? Date
        let notice = automatic.takeNotice()
        if let notice, told == nil, defaults.object(forKey: AutomaticUpdateKeys.told) != nil { tellAgainUnlessShown(notice) }
        return notice
    }

    private func tellAgainUnlessShown(_ notice: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if AllInOneIMEInputController.activeController?.notice != notice { self?.automatic.tellAgain() }
        }
    }

    static func timeAsleep() -> TimeInterval {
        let total = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW), awake = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        return (TimeInterval(total) - TimeInterval(awake)) / 1_000_000_000
    }

    func watchForQuiet() {
        guard quietTimer == nil, wantsQuietInstall else { return }
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.quietStep() }
        }
        timer.tolerance = 15
        RunLoop.main.add(timer, forMode: .default)
        quietTimer = timer
        quietStep()
    }

    private var wantsQuietInstall: Bool {
        guard checksInBackground, let available else { return false }
        return automatic.mayInstall(available)
    }

    private func quietStep() {
        guard wantsQuietInstall else {
            quietTimer?.invalidate()
            quietTimer = nil
            return
        }
        guard quietTask == nil else { return }
        let automatic = automatic
        quietTask = Task { [weak self] in
            await automatic.step()
            self?.quietTask = nil
        }
    }

    func quiet() -> UpdateQuiet {
        let controller = AllInOneIMEInputController.activeController
        let composer = controller?.composer
        let uptime = ProcessInfo.processInfo.systemUptime
        activity.look(uptime: uptime, asleep: Self.timeAsleep())
        var quiet = UpdateQuiet(lastKey: max(activity.last, lastKey ?? activity.last, uptime - secondsSinceAnyKey()))
        quiet.composing = composer?.isComposing == true || controller?.hasMarkedText == true
            || controller?.typingTask != nil || controller?.pendingReplace != nil || TranslateModeShared.state.isOn
        quiet.draft = DraftKeeper.shared.owner != nil || SettingsReportDraft.shared.report != nil
        quiet.panelOpen = CandidatePanel.shared.isShowing || FloatingPanel.shared.isShowing || KeyboardLockScreen.shared.isShowing || NSApp.isHidden
            || NSApp.windows.contains { ($0.isVisible || $0.isMiniaturized) && $0.styleMask.contains(.titled) }
            || RunLoop.main.currentMode == .eventTracking || RunLoop.main.currentMode == .modalPanel
        if case .translating = composer?.phase { quiet.answering = true }
        quiet.answering = quiet.answering || ScriptTasks.shared.runs.contains { $0.outcome == .running }
        quiet.agentRunning = AgentMonitor.shared.hasRunningTask
        quiet.recording = composer.map { $0.voice != .off } ?? false
        quiet.settingsOpen = SettingsWindow.shared.isVisible
        quiet.transferring = transferring
        return quiet
    }

    private var transferring: Bool {
        LanguagePackManager.shared.isTransferring || !ExtensionSourceController.shared.busy.isEmpty
            || ICloudSyncController.shared.running || !VoiceInput.downloads.isEmpty
    }
}
