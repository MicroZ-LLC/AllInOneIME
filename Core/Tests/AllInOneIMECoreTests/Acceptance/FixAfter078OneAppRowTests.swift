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
// The rows are as the Mac shell hands them to the one @ list: each app's bundle identifier on it (`SearchResult.bundleID`,
// read by the shell, never on the key here). Copies of one app are the same identifier and the same name; two apps that
// share an identifier under other names (Xcode.app and Xcode-beta.app) are two apps the user tells apart, each its row.
// (Which copy the one row opens, and that for the input method's own identifier it is the running copy, `Bundle.main`,
// is the Mac shell's: not here.)
struct FixAfter078OneAppRowTests {
    /// The row of `name`.app in `folder`, identified as `identifier`, as the shell lists it (the name without ".app").
    static func app(_ name: String, in folder: String, identifier: String) -> SearchResult {
        var result = SearchResult(name: name, path: "/Users/someone/\(folder)/\(name).app")
        result.bundleID = identifier
        return result
    }

    static let settingsID = "com.allinoneime.settings"

    /// The one @ list for `text` (its letters may name a command too), with `instant` known at once and `files` from
    /// Spotlight.
    func rows(_ text: String = "settings", instant: [SearchResult], files: [SearchResult]) -> [OneAt.Action] {
        let commands = Command.builtins
        let named = Command.palette(text, in: commands, usage: CommandUsage(), app: nil, limit: .max)
        return OneAt.actions(OneAt.Input(text: text, letters: text, commands: commands, named: named,
                                         mainLanguage: .english, instant: { _ in instant }, files: files))
    }

    /// The paths of the rows that open something.
    func opened(_ rows: [OneAt.Action]) -> [String] {
        rows.compactMap { if case let .open(result) = $0 { result.path } else { nil } }
    }

    /// Three copies of AllInOneIME Settings.app: one known at once (an app folder's), two found by Spotlight (build
    /// folders'). One row opens it, not three.
    @Test func threeCopiesOfOneAppAreOneRow() {
        let installed = Self.app("AllInOneIME Settings", in: "Applications", identifier: Self.settingsID)
        let build1 = Self.app("AllInOneIME Settings", in: "code/AllInOneIME/build/Release", identifier: Self.settingsID)
        let build2 = Self.app("AllInOneIME Settings", in: "workspace/old-checkout/build/Release", identifier: Self.settingsID)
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
    @Test func otherAppsKeepTheirRows() {
        let settings = Self.app("AllInOneIME Settings", in: "Applications", identifier: Self.settingsID)
        let other = Self.app("AllInOneIME Settings", in: "Downloads/Other", identifier: "com.example.other-settings")
        let copy = Self.app("AllInOneIME Settings", in: "code/build", identifier: Self.settingsID)
        let shown = opened(rows(instant: [settings], files: [other, copy]))
        #expect(shown.contains(other.path), "another app (its own identifier) lost its row: \(shown)")
        #expect(shown.filter { $0 == settings.path || $0 == copy.path }.count == 1, "\(shown)")
    }

    /// Xcode.app and Xcode-beta.app share one bundle identifier but are two apps the user picks between by name: a row
    /// each, wherever they were found.
    @Test func appsSharingAnIdentifierUnderOtherNamesKeepTheirRows() {
        let xcode = Self.app("Xcode", in: "Applications", identifier: "com.apple.dt.Xcode")
        let beta = Self.app("Xcode-beta", in: "Applications", identifier: "com.apple.dt.Xcode")
        for (instant, files) in [([xcode], [beta]), ([], [xcode, beta]), ([xcode, beta], [])] {
            let shown = opened(rows("xcode", instant: instant, files: files))
            #expect(shown.contains(xcode.path) && shown.contains(beta.path), "\(shown)")
        }
    }
}
