import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for the Doctor ("Check for problems") on a config file an earlier version wrote (0.7.7;
// the owner's decision of 2026-12-01, D1: voice input is off unless the user turns it on in this version or later),
// written from the decision's text only: an older file still holds `"voiceInput": true`, which every earlier version
// wrote; the Doctor shows no problem about unknown keys for it, and voice stays off.
//
// The fixtures are DoctorAcceptanceTests.swift's (`Doc`).

@Suite("Doctor: an older config file's voiceInput")
struct DoctorOlderConfigAcceptanceTests {
    /// A setup with nothing wrong whose config file holds `extra` beside what this version writes, read as the app
    /// reads it.
    private func facts(fileAlsoHolds extra: [String: Any]) throws -> Doctor.Facts {
        var facts = Doc.healthy
        let data = try #require(facts.configData)
        var file = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        file["voiceInputOn"] = nil  // an earlier version never wrote it
        file.merge(extra) { $1 }
        let older = try JSONSerialization.data(withJSONObject: file, options: .sortedKeys)
        facts.configData = older
        facts.config = try JSONDecoder().decode(Config.self, from: older)
        return facts
    }

    @Test(arguments: [false, true])
    func anOlderFilesVoiceInputShowsNoProblemAboutUnknownKeys(_ chinese: Bool) throws {
        let facts = try facts(fileAlsoHolds: ["voiceInput": true])
        let config = Doc.findings(facts, .config, chinese: chinese)
        #expect(config.map(\.status) == [.ok], "\(config.map { $0.text(chinese: chinese) })")
        let all = Doctor.findings(facts, chinese: chinese)
        let naming = all.filter { $0.text(chinese: chinese).contains("voiceInput") }
        #expect(naming.isEmpty, "\(naming.map { $0.text(chinese: chinese) })")
        #expect(all.allSatisfy { $0.status == .ok }, "\(all.filter { $0.status != .ok }.map { $0.text(chinese: chinese) })")
    }

    /// A key no version knows is still told, and only that one is named.
    @Test func aKeyNoVersionKnowsBesideItIsStillToldAlone() throws {
        let facts = try facts(fileAlsoHolds: ["voiceInput": true, "futureSetting": 1])
        let config = Doc.findings(facts, .config)
        #expect(config.map(\.status) == [.warning])
        let text = config.map { $0.text(chinese: false) }.joined(separator: "\n")
        #expect(text.contains("futureSetting") && !text.contains("voiceInput"), "\(text)")
    }

    /// Voice stays off for that file: the microphone, not allowed, is no problem, as voice isn't used.
    @Test func voiceStaysOffForAnOlderFile() throws {
        var facts = try facts(fileAlsoHolds: ["voiceInput": true])
        #expect(facts.config?.voiceInput == false)
        facts.microphone = .denied
        let permissions = Doc.findings(facts, .permissions)
        #expect(!permissions.contains { $0.fix == .openPrivacy(.microphone) })
        #expect(permissions.allSatisfy { $0.status == .ok }, "\(permissions.map { $0.text(chinese: false) })")
        // The other side: once the user turned it on (the file then holds `voiceInputOn`), the microphone is needed.
        var on = try self.facts(fileAlsoHolds: ["voiceInput": true, "voiceInputOn": true])
        on.microphone = .denied
        #expect(Doc.findings(on, .permissions).contains { $0.status == .problem && $0.fix == .openPrivacy(.microphone) })
        #expect(Doc.findings(on, .config).map(\.status) == [.ok])
    }
}
