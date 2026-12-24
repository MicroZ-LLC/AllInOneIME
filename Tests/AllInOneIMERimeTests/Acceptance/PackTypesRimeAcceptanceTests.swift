import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

@Suite("Does the pack type: librime", .enabled(if: PackSwitchRime.runs, PackSwitchRime.needs))
struct PackTypesRimeAcceptanceTests {
    @Test func aHealthyPackTypesInEveryWayTheSettingsOffer() throws { try PackSwitchRime.run("types-every-way") }
    @Test func aPackWhoseMainTableIsCutOffIsNeverSaidToType() throws {
        let said = try PackSwitchRime.output(of: "types-cut-table")
        #expect(said.contains("PACKSWITCH_RIME_TYPES:whole:true"), "the test never came to the pack that is cut off:\n\(said.suffix(2_000))")
        #expect(!said.contains("PACKSWITCH_RIME_TYPES:cut off:true"), "\(said.suffix(2_000))")
    }

    @Test func aPackWithoutTheSchemaDoesNotType() throws { try PackSwitchRime.run("types-no-schema") }
    @Test func aPackWithoutAShuangpinSchemaDoesNotTypeInIt() throws { try PackSwitchRime.run("types-no-shuangpin") }
    @Test func thereIsNoAnswerWhileRimeIsNotReady() throws { try PackSwitchRime.run("types-not-ready") }
    @Test func aSessionThatDiesInTheTrialIsNoAnswer() throws { try PackSwitchRime.run("types-session-dies") }
    @Test func theTrialLearnsNothingAndLeavesNothingBehind() throws { try PackSwitchRime.run("types-leaves-nothing") }
    @Test func theSessionFromBeforeTheTrialStillWorks() throws { try PackSwitchRime.run("types-beside-the-users") }

    static let schemaFiles = ["rime_ice.schema.yaml", "build/rime_ice.schema.yaml"]

    static func remove(_ paths: [String], from pack: URL) throws {
        for path in paths {
            let file = pack.appendingPathComponent(path)
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        }
    }

    static func cutToHalf(_ path: String, of pack: URL) throws {
        let whole = try Data(contentsOf: pack.appendingPathComponent(path), options: .mappedIfSafe)
        try RimeWithPacks.write(Data(whole.prefix(whole.count / 2)), to: path, of: pack)
    }

    static func types(_ scheme: PinyinScheme = .full) -> Bool? { RimeService.shared.types(scheme) }

    static func tell(_ pack: String) {
        print("PACKSWITCH_RIME_TYPES:\(pack):\(types() == true)")
        fflush(stdout)
    }

    private static let original = RimeService.shared.api.pointee
    private static let syncAtTheNextKey = Locked(initialState: false)

    static let scenarios: [String: PackSwitchRime.Scenario] = [
        "types-every-way": { root in
            let rime = try RimeWithPacks.started(root)
            #expect(types() == true, "\(PinyinScheme.full.rawValue)")
            for scheme in PinyinScheme.others {
                try rime.redeploy(scheme)
                #expect(RimeService.shared.deploymentStatus == .succeeded, "\(scheme.rawValue)")
                #expect(types(scheme) == true, "\(scheme.rawValue)")
                RimeTyping.expectClean(try RimeTyping.session(), "the trial of \(scheme.rawValue)")
            }
        },

        "types-cut-table": { root in
            let rime = try RimeWithPacks.started(root)
            tell("whole")
            try rime.putIn(rime.make("1.2.0") { try cutToHalf("build/rime_ice.table.bin", of: $0) })
            try rime.redeploy()
            tell("cut off")
        },

        "types-no-schema": { root in
            let rime = try RimeWithPacks(root)
            try rime.putIn(rime.make("1.2.0") { try remove(schemaFiles, from: $0) })
            try rime.start()
            #expect(types() == false)
        },

        "types-no-shuangpin": { root in
            let rime = try RimeWithPacks(root)
            try rime.putIn(rime.make("1.2.0") { try remove(["double_pinyin_flypy.schema.yaml"], from: $0) })
            try rime.start(.xiaohe)
            #expect(types(.xiaohe) == false)
            #expect(types() == true, "full pinyin is whole in it")
        },

        "types-not-ready": { root in
            #expect(types() == nil, "before Rime starts")
            let rime = try RimeWithPacks.started(root)
            #expect(types() == true)

            let whileItStarts = Locked<[Bool?]>(initialState: [])
            RimeService.shared.beforeMaintenance = {
                let answer = types()
                whileItStarts.withLock { $0.append(answer) }
            }
            RimeService.shared.redeploy()
            RimeService.shared.beforeMaintenance = nil
            #expect(whileItStarts.withLock { $0 } == [nil], "while a redeploy starts")

            var whileItDeploys: [Bool?] = []
            while !RimeService.shared.isReady, whileItDeploys.count < 6_000 {
                whileItDeploys.append(types())
                Thread.sleep(forTimeInterval: 0.02)
            }
            #expect(!whileItDeploys.isEmpty && !whileItDeploys.contains(false), "while Rime deploys: \(whileItDeploys)")
            try rime.waitUntilReady()
            #expect(types() == true, "once it is ready")
        },

        "types-session-dies": { root in
            let rime = try RimeWithPacks.started(root)
            let service = RimeService.shared, generation = service.generation
            _ = original
            service.api.pointee.process_key = { session, key, mask in
                let sync = PackTypesRimeAcceptanceTests.syncAtTheNextKey.withLock { due in
                    defer { due = false }
                    return due
                }
                if sync { _ = RimeService.shared.syncUserData() }
                return PackTypesRimeAcceptanceTests.original.process_key(session, key, mask)
            }
            syncAtTheNextKey.withLock { $0 = true }
            let answer = types()
            #expect(service.generation == generation + 1, "a sync ran while the trial typed")
            #expect(answer == nil, "the sync ended the session: \(String(describing: answer))")
            try rime.waitUntilReady()
            #expect(types() == true, "asked again")
        },

        "types-leaves-nothing": { root in
            let rime = try RimeWithPacks.started(root)
            let session = try RimeTyping.session()
            RimeService.shared.handBack(session)
            for round in 1...3 { #expect(types() == true, "\(round)") }
            let next = try RimeTyping.session()
            #expect(next === session, "the trial hands its session back")
            RimeTyping.expectClean(next, "the trial")
            #expect(RimeTyping.candidates("nihao", in: next).contains("你好"), "it types")
            let learned = try rime.learnedWords()
            #expect(learned.isEmpty, "the trial learned \(learned)")

            let after = try RimeTyping.session()
            try RimeTyping.put(["你好"], typing: "nihao", in: after)
            #expect(try rime.learnedWords().contains { $0.contains("你好") }, "a word put in is learned")
        },

        "types-beside-the-users": { root in
            _ = try RimeWithPacks.started(root)
            let users = try RimeTyping.session()
            type("niha", into: users)
            #expect(types() == true)
            #expect(users.isValid && users.rawInput == "niha", "the keys typed before: \(users.rawInput)")
            type("o", into: users)
            try RimeTyping.pick("你好", in: users)
            #expect(users.takeCommit() == "你好")
            let next = try RimeTyping.session()
            #expect(next !== users, "the session in use isn't given to another field")
            RimeTyping.expectClean(next, "the trial beside a session in use")
        },
    ]
}
