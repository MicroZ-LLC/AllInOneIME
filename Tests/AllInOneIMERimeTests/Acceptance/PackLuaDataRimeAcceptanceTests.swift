import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

@Suite("The data files in a pack's lua folder: librime")
struct PackLuaDataRimeAcceptanceTests {
    @Test(.enabled(if: PackSwitchRime.runs, PackSwitchRime.needs))
    func aDataFileOfThePackIsInTheUsersFolderAndIsRenewedWithTheNextPack() throws {
        try PackSwitchRime.run("lua-data", "lua-data-next-start")
    }

    @Test(.enabled(if: PackSwitchRime.runs, PackSwitchRime.needs))
    func aFileTheUserMadeOrChangedIsNeverOverwritten() throws { try PackSwitchRime.run("lua-data-of-the-user", "lua-data-of-the-user-next-start") }

    @Test(.enabled(if: PackSwitchRime.runs, PackSwitchRime.needs))
    func codeAndTheLicenseAreNotCopied() throws { try PackSwitchRime.run("lua-code") }

    @Test(.enabled(if: PackSwitchRime.worker == nil))
    func theLunarDatabaseAnEarlierVersionCopiedIsRenewed() throws {
        let root = TestScratch.temporary("pack-lua-old-record-\(UUID().uuidString)"), fm = FileManager.default
        defer { try? fm.removeItem(at: root) }
        let pack = root.appendingPathComponent("pack"), user = root.appendingPathComponent("Rime")
        for folder in [pack, user] {
            try fm.createDirectory(at: folder.appendingPathComponent("lua"), withIntermediateDirectories: true)
        }
        try Data("lunar 2".utf8).write(to: pack.appendingPathComponent("lua/lunar.db"))
        let copy = user.appendingPathComponent("lua/lunar.db")
        try Data("lunar 1".utf8).write(to: copy)
        let changed = try #require(fm.attributesOfItem(atPath: copy.path)[.modificationDate] as? Date).timeIntervalSince1970
        let record = ["source": ["size": 7, "modified": changed - 86_400], "copy": ["size": 7, "modified": changed]]
        try JSONEncoder().encode(record).write(to: user.appendingPathComponent("lua/lunar.db.allinoneime.json"))
        try RimeService.prepareUserFolder(sharedDataDir: pack, userDataDir: user, logDir: nil, openCCDir: nil)
        #expect(try String(contentsOf: copy, encoding: .utf8) == "lunar 2")
    }

    static func lua(_ files: [String: String], in pack: URL) throws {
        for (name, text) in files { try RimeWithPacks.write(Data(text.utf8), to: "lua/\(name)", of: pack) }
    }

    static func users(_ name: String, _ rime: RimeWithPacks) -> String? {
        (try? Data(contentsOf: rime.user.appendingPathComponent("lua/\(name)"))).map { String(decoding: $0, as: UTF8.self) }
    }

    static func setUsers(_ name: String, _ text: String, _ rime: RimeWithPacks) throws {
        let file = rime.user.appendingPathComponent("lua/\(name)")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    static func expect(_ files: [String: String], _ rime: RimeWithPacks, _ when: String) {
        for (name, text) in files.sorted(by: { $0.key < $1.key }) {
            let there = users(name, rime)
            #expect(there == text, "\(when): lua/\(name) in the user's Rime folder: \(there ?? "not there")")
        }
    }

    static let first = ["terms.txt": "terms 1", "moon.db": "moon\u{0}1"]
    static let second = ["terms.txt": "terms 2, longer", "moon.db": "moon\u{0}2", "later.txt": "from the second pack on"]
    static let third = ["terms.txt": "terms 3", "moon.db": "moon\u{0}3", "later.txt": "from the third pack"]
    static let mine = ["terms.txt": "terms of the user", "own.db": "a database of the user"]

    static let scenarios: [String: PackSwitchRime.Scenario] = [
        "lua-data": { root in
            let rime = try RimeWithPacks(root)
            try rime.putIn(rime.make("1.1.0") { try lua(first, in: $0) })
            try rime.start()
            expect(first, rime, "after the start")
            #expect(users("later.txt", rime) == nil)
            #expect(FileManager.default.contentsEqual(atPath: rime.live.appendingPathComponent("lua/lunar.db").path,
                                                      andPath: rime.user.appendingPathComponent("lua/lunar.db").path), "lunar.db")

            let earlier = try rime.putIn(rime.make("1.2.0") { try lua(second, in: $0) })
            try rime.redeploy()
            expect(second, rime, "with the next pack")
            #expect(RimeService.shared.types(.full) == true)

            try rime.putIn(earlier)
            try rime.redeploy()
            expect(first, rime, "back with the pack before")
        },

        "lua-data-next-start": { root in
            let rime = try RimeWithPacks(root)
            expect(first, rime, "before the start")
            try rime.putIn(rime.make("1.3.0") { try lua(third, in: $0) })
            try rime.start()
            expect(third, rime, "after a start with the next pack")
        },

        "lua-data-of-the-user": { root in
            let rime = try RimeWithPacks(root), fm = FileManager.default
            try setUsers("terms.txt", "terms of the user", rime)
            let elsewhere = root.appendingPathComponent("moon of the user.db"), link = rime.user.appendingPathComponent("lua/moon.db")
            try Data("linked".utf8).write(to: elsewhere)
            try fm.createSymbolicLink(at: link, withDestinationURL: elsewhere)
            try rime.putIn(rime.make("1.1.0") { try lua(first.merging(["changed.txt": "changed.txt 1"]) { $1 }, in: $0) })
            try rime.start()
            expect(["terms.txt": "terms of the user", "moon.db": "linked", "changed.txt": "changed.txt 1"], rime, "after the start")

            try setUsers("changed.txt", "changed.txt U", rime)
            try setUsers("own.db", "a database of the user", rime)
            let next = second.merging(["changed.txt": "changed.txt 2", "own.db": "a database of the pack"]) { $1 }
            try rime.putIn(rime.make("1.2.0") { try lua(next, in: $0) })
            try rime.redeploy()
            expect(mine.merging(["moon.db": "linked", "changed.txt": "changed.txt U", "later.txt": "from the second pack on"]) { $1 }, rime,
                   "with the next pack")
            #expect(try fm.destinationOfSymbolicLink(atPath: link.path) == elsewhere.path)
        },

        "lua-data-of-the-user-next-start": { root in
            let rime = try RimeWithPacks(root)
            let next = third.merging(["changed.txt": "changed.txt 3", "own.db": "another database of the pack"]) { $1 }
            try rime.putIn(rime.make("1.3.0") { try lua(next, in: $0) })
            try rime.start()
            expect(mine.merging(["moon.db": "linked", "changed.txt": "changed.txt U", "later.txt": "from the third pack"]) { $1 }, rime,
                   "after a start with the next pack")
        },

        "lua-code": { root in
            let rime = try RimeWithPacks(root)
            let code = ["native.so": "\u{7F}ELF", "native.dylib": "\u{7}", "script.lua": "return 1", "chunk.luac": "\u{1B}Lua",
                        "chunk.txt": "\u{1B}Lua", "LICENSE": "a licence"]
            try rime.putIn(rime.make("1.1.0") { try lua(code.merging(first) { $1 }, in: $0) })
            try rime.start()
            expect(first, rime, "after the start")
            for name in code.keys.sorted() {
                #expect(users(name, rime) == nil, "lua/\(name) was copied into the user's Rime folder")
            }
            let scripts = try FileManager.default.contentsOfDirectory(atPath: rime.user.appendingPathComponent("lua").path)
                .filter { $0.hasSuffix(".lua") }
            #expect(scripts.isEmpty, "\(scripts)")
        },
    ]
}
