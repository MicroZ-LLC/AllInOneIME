import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension SelfTest {
    static func testUpdates(_ controller: AllInOneIMEInputController, snapshotDirectory: URL) {
        section("updates (nothing checked, downloaded or installed)")
        let updates = UpdateController.shared
        let before = (updates.state, updates.lastChecked, updates.lastResult, updates.updatesInPlace)
        defer { (updates.state, updates.lastChecked, updates.lastResult, updates.updatesInPlace) = before }
        updates.updatesInPlace = true
        let pickedBefore = UIText.choice
        defer { UIText.choice = pickedBefore }
        UIText.choice = "en"
        let sample = UpdateManifest.sample(version: "9.9.0")
        updates.lastChecked = Date().addingTimeInterval(-3600)

        updates.state = .upToDate
        let titles = controller.menu()?.items.map(\.title) ?? []
        check(titles.last == tr("检查更新…", "Check for Updates…"), "the input menu ends with Check for Updates… (\(titles.suffix(2)))")
        updates.state = .available(sample)
        let offered = controller.menu()?.items.last?.title
        check(
            offered == tr("更新到 9.9.0…", "Update to 9.9.0…") && updates.available == sample,
            "…and offers the update once one is known (\(offered ?? "none"))")
        updates.state = .needsNewerSystem(sample)
        check(
            updates.available == nil && controller.menu()?.items.last?.title == tr("检查更新…", "Check for Updates…"),
            "an update for a newer macOS isn't offered")
        UIText.choice = "en"
        check(UpdateText.available("9.9.0") == "AllInOneIME 9.9.0 is available", "the panel's notice")
        let refused = UpdateText.describe(UpdateError.invalidApp("AllInOneIME.app doesn't start"))
        check(
            refused.components(separatedBy: "nothing was changed").count == 2, "a refused update says nothing was changed once (\(refused))"
        )
        UIText.choice = "zh"
        check(
            UpdateText.available("9.9.0") == "AllInOneIME 9.9.0 可以更新了"
                && UpdateText.describe(UpdateError.hashMismatch).hasPrefix("下载的文件"), "…in Chinese too")
        UIText.choice = "en"
        let notice = UpdateNotice.available(sample)
        check(
            notice.title == "AllInOneIME 9.9.0 is available" && notice.body == "Updates from inside the app, with one click.",
            "a new version's notification says which and what's new (\(notice.title) | \(notice.body))")

        let model = SettingsModel(configURL: Config.defaultURL, persists: false)
        let states: [(String, UpdateController.State, UpdateResult?)] = [
            ("current", .upToDate, nil),
            ("checking", .checking, nil),
            ("available", .available(sample), nil),
            ("downloading", .downloading(sample, 0.42), nil),
            ("installing", .installing(sample), nil),
            ("failed", .failed(UpdateText.describe(UpdateError.hashMismatch), sample), nil),
            ("needs-macos", .needsNewerSystem(UpdateManifest.sample(version: "9.9.0", minimumSystem: "99.0")), nil),
            ("updated", .upToDate, UpdateResult(from: "0.6.2", to: AppVersion.string, ok: true)),
            ("moved", .upToDate, UpdateResult(from: "0.7.1", to: SystemIdentity.since, ok: true)),
            ("rolled-back", .upToDate, UpdateResult(from: AppVersion.string, to: "9.9.0", ok: false, error: "it didn't start")),
            ("not-started", .upToDate, UpdateResult(from: "0.6.2", to: AppVersion.string, ok: true, launchError: "open exited 1: -600")),
        ]
        var rendered = 0
        for (name, state, result) in states {
            updates.state = state
            updates.lastResult = result
            let url = snapshotDirectory.appendingPathComponent("settings-about-update-\(name).png")
            try? FileManager.default.removeItem(at: url)
            SettingsImage.render(model, page: .about, to: url) { _ = pump(timeout: $0) { false } }
            if FileManager.default.fileExists(atPath: url.path) { rendered += 1 }
        }
        check(rendered == states.count, "the About page's Updates card renders in each state (\(rendered)/\(states.count))")
        let status = InputSourceStatus.shared
        let needed = status.needsAdding
        status.needsAdding = true
        updates.state = .upToDate
        updates.lastResult = UpdateResult(from: "0.7.1", to: SystemIdentity.since, ok: true)
        let step = snapshotDirectory.appendingPathComponent("settings-about-input-source-step.png")
        try? FileManager.default.removeItem(at: step)
        SettingsImage.render(model, page: .about, to: step) { _ = pump(timeout: $0) { false } }
        status.needsAdding = needed
        check(FileManager.default.fileExists(atPath: step.path), "the About page puts the step to add the input source first")
        model.config.checkForUpdates = false
        updates.state = .available(sample)
        updates.lastResult = nil
        let off = snapshotDirectory.appendingPathComponent("settings-about-update-not-checking.png")
        try? FileManager.default.removeItem(at: off)
        SettingsImage.render(model, page: .about, to: off) { _ = pump(timeout: $0) { false } }
        check(FileManager.default.fileExists(atPath: off.path), "…and with checking off")
        check(Config.default.checkForUpdates, "checking for updates is on by default")
        testInstallingSetting(model, snapshotDirectory: snapshotDirectory)
    }

    private static func testInstallingSetting(_ model: SettingsModel, snapshotDirectory: URL) {
        check(Config.default.notifiesUpdates, "…and so is its notification")
        check(Config.default.installsUpdates, "…and installing them")
        (model.config.checkForUpdates, model.config.installsUpdates) = (true, false)
        let manual = snapshotDirectory.appendingPathComponent("settings-about-update-not-installing.png")
        try? FileManager.default.removeItem(at: manual)
        SettingsImage.render(model, page: .about, to: manual) { _ = pump(timeout: $0) { false } }
        check(FileManager.default.fileExists(atPath: manual.path), "the About page renders with installing updates off")
    }
}
