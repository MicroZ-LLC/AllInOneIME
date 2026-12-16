import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance test for F1 of the last UI fixes before 0.7.8 (aio-notes/fixafter078/SPEC.md), written from the spec by a
// separate agent (AGENTS.md rules 11, 20). Seen: "~settings" listed "Open AllInOneIME Settings · app · ~open" three
// times, one row for each copy of AllInOneIME Settings.app on the Mac (build folders hold old copies), as what is
// known at once (`OneAt.Input.instant`: the app index) and as the files Spotlight found (`OneAt.Input.files`).
// Spec: app results never hold more than one row per bundle identifier.
//
// The copies here are real bundles in a scratch folder, each with its Contents/Info.plist (CFBundleIdentifier,
// CFBundleName), as macOS keeps them; their rows are what the shell hands the one @ list for them. What the bundle
// identifier is, is read from the bundle itself: the test sets nothing else on a result. (Which copy the one row opens,
// and that for the input method's own identifier it is the running copy, `Bundle.main`, is the Mac shell's: not here.)
struct FixAfter078OneAppRowTests {
    /// A scratch folder with `.app` bundles in it.
    final class Copies: @unchecked Sendable {
        let root = TestScratch.temporary("fixafter078-apps-\(UUID().uuidString)", isDirectory: true)

        init() throws { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }

        deinit { try? FileManager.default.removeItem(at: root) }

        /// A bundle `name`.app in `folder` (under the scratch folder), identified as `identifier`: its row as the shell
        /// lists it (the name without ".app").
        func app(_ name: String, in folder: String, identifier: String) throws -> SearchResult {
            let bundle = root.appendingPathComponent(folder, isDirectory: true).appendingPathComponent(name + ".app", isDirectory: true)
            let contents = bundle.appendingPathComponent("Contents", isDirectory: true)
            try FileManager.default.createDirectory(at: contents.appendingPathComponent("MacOS", isDirectory: true),
                                                    withIntermediateDirectories: true)
            let info: [String: Any] = ["CFBundleIdentifier": identifier, "CFBundleName": name, "CFBundleDisplayName": name,
                                       "CFBundlePackageType": "APPL", "CFBundleExecutable": name]
            let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
            return SearchResult(name: name, path: bundle.path)
        }
    }

    static let settingsID = "com.allinoneime.settings"

    /// The one @ list for "settings" (its letters name the Settings command too), with `instant` known at once and
    /// `files` from Spotlight.
    func rows(instant: [SearchResult], files: [SearchResult]) -> [OneAt.Action] {
        let commands = Command.builtins
        let named = Command.palette("settings", in: commands, usage: CommandUsage(), app: nil, limit: .max)
        return OneAt.actions(OneAt.Input(text: "settings", letters: "settings", commands: commands, named: named,
                                         mainLanguage: .english, instant: { _ in instant }, files: files))
    }

    /// The paths of the rows that open something.
    func opened(_ rows: [OneAt.Action]) -> [String] {
        rows.compactMap { if case let .open(result) = $0 { result.path } else { nil } }
    }

    /// Three copies of AllInOneIME Settings.app: one known at once (an app folder's), two found by Spotlight (build
    /// folders'). One row opens it, not three.
    @Test func threeCopiesOfOneAppAreOneRow() throws {
        let copies = try Copies()
        let installed = try copies.app("AllInOneIME Settings", in: "Applications", identifier: Self.settingsID)
        let build1 = try copies.app("AllInOneIME Settings", in: "code/AllInOneIME/build/Release", identifier: Self.settingsID)
        let build2 = try copies.app("AllInOneIME Settings", in: "workspace/old-checkout/build/Release", identifier: Self.settingsID)
        let all = Set([installed.path, build1.path, build2.path])
        let shown = opened(rows(instant: [installed], files: [build1, build2]))
        #expect(shown.filter(all.contains).count == 1, "rows for the same app: \(shown)")
        // All three found by Spotlight alone: one row all the same.
        let found = opened(rows(instant: [], files: [installed, build1, build2]))
        #expect(found.filter(all.contains).count == 1, "rows for the same app: \(found)")
        // All three known at once: one row.
        let known = opened(rows(instant: [installed, build1, build2], files: []))
        #expect(known.filter(all.contains).count == 1, "rows for the same app: \(known)")
    }

    /// Two apps with other bundle identifiers keep a row each, however alike their names: one row per identifier, not
    /// per name. A copy of either still adds none.
    @Test func otherAppsKeepTheirRows() throws {
        let copies = try Copies()
        let settings = try copies.app("AllInOneIME Settings", in: "Applications", identifier: Self.settingsID)
        let other = try copies.app("AllInOneIME Settings", in: "Downloads/Other", identifier: "com.example.other-settings")
        let copy = try copies.app("AllInOneIME Settings", in: "code/build", identifier: Self.settingsID)
        let shown = opened(rows(instant: [settings], files: [other, copy]))
        #expect(shown.contains(other.path), "another app (its own identifier) lost its row: \(shown)")
        #expect(shown.filter { $0 == settings.path || $0 == copy.path }.count == 1, "\(shown)")
    }
}
