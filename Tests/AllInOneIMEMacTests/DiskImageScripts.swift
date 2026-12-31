import Foundation
import Testing

enum DiskImageScripts {
    static let names = ["Scripts/make-dmg.sh", "Scripts/stage-dmg-files.sh"]

    static func copies() throws -> [(name: String, copies: [String])] {
        try names.map { name in
            let script = try String(contentsOf: StringCatalogTests.root.appendingPathComponent(name), encoding: .utf8)
            let copies = script.replacingOccurrences(of: "\\\n", with: " ").components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.hasPrefix("#") && $0.contains("$stage/") }
            try #require(!copies.isEmpty, "\(name) copies nothing into the disk image's folder any more: which script does?")
            return (name, copies)
        }
    }
}

struct DiskImageLicencesTests {
    @Test func bothWaysToMakeTheDiskImageStageTheLicencesItNeeds() throws {
        let root = StringCatalogTests.root
        func read(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        }
        #expect(try read("Scripts/make-dmg.sh").contains(#""$repo/Scripts/stage-dmg-files.sh" "$stage""#))
        #expect(try read("Makefile").contains(#"Scripts/stage-dmg-files.sh "$(PARTS_DIR)/dmg-stage""#))
        let staged = try DiskImageScripts.copies().filter { $0.name == "Scripts/stage-dmg-files.sh" }.flatMap { $0.copies }
        for (source, name) in [("$repo/LICENSE", "LICENSE.txt"),
                               ("$repo/Resources/licenses/GPL-3.0.txt", "LICENSE-GPL-3.0.txt"),
                               ("$thirdparty/rime-aux-code/rime-wubi/LICENSE", "LICENSE-Zhuyin-data-LGPL-3.0.txt"),
                               ("$thirdparty/rime-aux-code/rime-wubi/LICENSE", "LICENSE-Wubi-data-LGPL-3.0.txt"),
                               ("$repo/THIRD_PARTY_NOTICES.md", "THIRD_PARTY_NOTICES.md")] {
            #expect(staged.contains(#"cp "\#(source)" "$stage/\#(name)""#), "the disk image needs \(name)")
        }
    }
}
