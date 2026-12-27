import AllInOneIMECore
import AppKit

extension SelfTest {
    struct Needs: OptionSet {
        let rawValue: Int
        static let composing = Needs(rawValue: 1 << 0)
        static let bedrock = Needs(rawValue: 1 << 1)
    }

    static let noCredentials = "no Bedrock credentials"
    static let secureInputOn = "secure input (a password field?)"
    static let screenLocked = "the screen is locked"
    static let noOnDeviceModel = "the on-device model isn't available here"
    static let noElectronHarness = "no Electron harness (ALLINONEIME_ELECTRON_HARNESS)"
    static let noSourceTree = "the core's source tree isn't on this Mac (ALLINONEIME_CORE_DIR, ALLINONEIME_SOURCE_ROOT)"

    static var coreFolder: (url: URL, named: Bool) {
        let named = ProcessInfo.processInfo.environment.filter { !$0.value.isEmpty }
        if let core = named["ALLINONEIME_CORE_DIR"] { return (URL(fileURLWithPath: core, isDirectory: true), true) }
        let root =
            named["ALLINONEIME_SOURCE_ROOT"].map { URL(fileURLWithPath: $0) }
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return (
            root.appendingPathComponent(".build/checkouts/AllInOneIME-Core", isDirectory: true), named["ALLINONEIME_SOURCE_ROOT"] != nil
        )
    }
    static let secureInputWait: TimeInterval = 30

    static var bedrockReady = false
    static var needs: Needs = []
    static var skipping: String?
    static var passed = 0
    static var skipped: [String: Int] = [:]
    static var checkedWithNeeds = 0
    static var secureInputStayed = false
    static var drawsOffscreen = false
    static var giveUp: () -> Void = {}

    static func useOwnConfig(in directory: URL) {
        UpdateController.shared.checksInBackground = false
        let user =
            (try? Data(contentsOf: Config.userURL))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        func value(_ key: String) -> String? {
            (user[key] as? String).map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        var config = Config.default
        config.provider = .bedrock
        config.awsProfile = value("awsProfile") ?? Config.default.awsProfile
        config.region = value("region") ?? Config.default.region
        config.jargonFile = directory.appendingPathComponent("selftest-jargon.txt").path
        let url = directory.appendingPathComponent("selftest-config.json")
        let written = (try? config.write(to: url)) != nil
        Config.selfTestURL = url
        bedrockReady = AWSCredentialResolver.shared.status(profile: config.awsProfile).isReady
        check(
            written,
            "the self-test's own config: \(url.path) (Bedrock, profile \(config.awsProfile), region "
                + "\(config.region ?? "the profile's"); \(bedrockReady ? "credentials found" : "no credentials: live Bedrock checks skipped"))"
        )
    }

    static func skip(_ what: String, _ reason: String) {
        print("– \(what) — skipped: \(reason)")
        skipped[reason, default: 0] += 1
    }

    static func section(_ title: String, needs: Needs = []) {
        print("— \(title)")
        needing(needs, announce: true)
    }

    @discardableResult
    static func needing(_ new: Needs, announce: Bool = false) -> Needs {
        let before = needs
        needs = new
        let reason: String? =
            if new.contains(.bedrock), !bedrockReady {
                noCredentials
            } else if new.contains(.composing), !secureInputGoes() {
                secureInputOn
            } else {
                nil
            }
        if let reason, announce || reason != skipping { print("  skipped: \(reason)") }
        if skipping != nil, reason == nil { giveUp() }
        skipping = reason
        return before
    }

    static func secureInputGoes() -> Bool {
        guard SecureInput.isOn, !drawsOffscreen else {
            secureInputStayed = false
            return true
        }
        endIfScreenLocked()
        guard !secureInputStayed else { return false }
        print("  secure input is on (\(SecureInput.ownerDescription())): waiting up to \(Int(secureInputWait)) s for it to go")
        let gone = pump(timeout: secureInputWait) { !SecureInput.isOn || isScreenLocked }
        endIfScreenLocked()
        secureInputStayed = !gone
        return gone
    }

    static var isScreenLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return (session?["CGSSessionScreenIsLocked"] as? Bool) == true || (session?["CGSSessionScreenIsLocked"] as? Int) == 1
    }

    static func endIfScreenLocked() {
        guard isScreenLocked, !drawsOffscreen else { return }
        print("  the screen is locked: the run ends here (unlock it and run again)")
        skip("everything from here on", screenLocked)
        exit(summary())
    }

    static let lockURL = URL(fileURLWithPath: "/tmp/allinoneime-selftest.lock")

    static func waitForOtherSelfTests() {
        let fd = open(lockURL.path, O_RDWR | O_CREAT | O_CLOEXEC, 0o666)
        guard fd >= 0 else { return }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            var buffer = [UInt8](repeating: 0, count: 32)
            let count = pread(fd, &buffer, buffer.count, 0)
            let pid = count > 0 ? String(decoding: buffer[..<count], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) : "?"
            print("  another self-test is running on this Mac (pid \(pid)): waiting for it to finish")
            fflush(stdout)
            flock(fd, LOCK_EX)
        }
        ftruncate(fd, 0)
        let pid = "\(getpid())\n"
        _ = pid.withCString { pwrite(fd, $0, strlen($0), 0) }
    }

    static func summary() -> Int32 {
        let skippedCount = skipped.values.reduce(0, +)
        let counts = "\(passed) passed, \(failures) failed, \(skippedCount) skipped"
        let reasons = skipped.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")
        let status: Int32
        if failures > 0 {
            print("SELFTEST FAILED (\(failures)): \(counts)\(reasons.isEmpty ? "" : " (\(reasons))")")
            status = 1
        } else if skippedCount == 0 {
            print("SELFTEST PASSED: \(counts)")
            status = 0
        } else if checkedWithNeeds == 0 {
            print(
                "Everything that composes in the field or asks the AI was skipped (\(reasons)): this run doesn't show the input method works."
            )
            print("SELFTEST SKIPPED: \(counts) (\(reasons))")
            status = 2
        } else {
            print("SELFTEST INCOMPLETE: \(counts) (\(reasons))")
            status = 2
        }
        let outcome = status == 0 ? "pass" : status == 1 ? "fail" : "incomplete"
        print(#"SELFTEST-RESULT {"passed":\#(passed),"failed":\#(failures),"skipped":\#(skippedCount),"status":"\#(outcome)"}"#)
        return status
    }
}
