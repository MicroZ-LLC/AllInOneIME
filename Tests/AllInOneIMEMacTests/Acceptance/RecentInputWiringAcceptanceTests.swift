import Foundation
import Testing

struct RecentInputWiringAcceptanceTests {
    private static let folder = "Sources/AllInOneIME"
    private static let askedElsewhereForKindsRecentInputDoesNotKnow: [String] = []

    private func function(_ name: String, in file: String) throws -> String {
        let found = try FollowUpFront078Source.functions(in: "\(Self.folder)/\(file)").filter { $0.name == name }
        try #require(found.count == 1, "\(file) has \(found.count) functions named \(name)")
        return found[0].whole
    }

    @Test func a8_onlyRecentInputAsksMacOSHowLongAgoAnEventWas() throws {
        let root = AuditCSource.root.appendingPathComponent(Self.folder)
        let names = try FileManager.default.subpathsOfDirectory(atPath: root.path).filter { $0.hasSuffix(".swift") }.sorted()
        try #require(names.count > 100, "the app's sources aren't in \(root.path)")
        let asking = try names.filter { try AuditCSource.code("\(Self.folder)/\($0)").contains("econdsSinceLastEventType") }
        #expect(asking == (["RecentInput.swift"] + Self.askedElsewhereForKindsRecentInputDoesNotKnow).sorted(),
                "files that ask macOS's own counters: \(asking)")
    }

    @Test(arguments: [("pointerMovedWithin", [".move"]), ("buttonUsedWithin", [".button"]), ("keyPressedWithin", [".key"]),
                      ("pointerUsedWithin", [".button", ".wheel"])])
    func a8_theSessionsCaretCheckAsksRecentInput(service: String, kinds: [String]) throws {
        let answer = try AuditCSource.block(try AuditCSource.code("\(Self.folder)/SessionServices+Mac.swift"), "services.\(service) = ")
        #expect(answer.contains("RecentInput.shared.used("), "\(answer)")
        let asked = [".button", ".wheel", ".key", ".move"].filter { answer.contains($0 + "]") || answer.contains($0 + ",") }
        #expect(asked == kinds, "\(service) asks for \(asked): \(answer)")
    }

    @Test func a8_iCloudSyncsIdleCheckAsksRecentInput() throws {
        let code = try AuditCSource.code("\(Self.folder)/ICloudSyncController.swift")
        let answer = try AuditCSource.block(code, "var secondsSinceKey: () -> TimeInterval = ")
        #expect(answer.contains("RecentInput.shared.secondsSinceKey"), "\(answer)")
        #expect(code.contains("secondsSinceKey() >= Self.rimeIdle"), "the learned words' sync no longer waits for the keyboard to rest")
    }

    @Test func a8_aModifierEventIsHandedOverAndSaysWhetherItComesFromTheKeyTap() throws {
        let body = try function("handleFlagsChanged", in: "InputController+ModifierCopies.swift")
        #expect(body.contains("RecentInput.shared.handedOver(event, atTap: "), "\(body)")
    }

    @Test func a8_aKeyEventOfTheAppIsHandedOver() throws {
        let handOver = try function("handedOver", in: "InputController+KeyTap.swift")
        #expect(handOver.contains("RecentInput.shared.handedOver(event)"), "\(handOver)")
        let keyDown = try function("handleKeyDown", in: "InputController.swift")
        #expect(keyDown.contains("if !atTap { handedOver(event) }"), "\(keyDown)")
    }

    @Test func a8_theKeyTapTellsRecentInputOfEachKeyPress() throws {
        let callback = try function("callback", in: "KeyGuard.swift")
        let told = try #require(callback.range(of: "RecentInput.shared.seen(.key)"), "\(callback)")
        let taken = try #require(callback.range(of: "state.route("), "\(callback)")
        #expect(told.lowerBound < taken.lowerBound, "a key that the tap takes is told too")
    }
}
