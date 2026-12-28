import Foundation
import Testing

@Suite(.serialized, .removesItsScratch)
struct SettingsCodePageAcceptanceTests {
    typealias Names = SettingsNames
    typealias Words = SettingsFivePagesAcceptanceTests.Words
    typealias Found = SettingsFoundRowsAcceptanceTests

    struct Item {
        var role: String
        var height: Int
        var text: String
    }

    static let picker = Words("Coding language", "编程语言")
    static let installed = Words("Installed Coding Languages", "已安装的编程语言")
    static let downloading = Words("Downloading the Go coding pack", "正在下载 Go 编程语言包")
    static let failed = Words("The Go coding pack didn't download", "Go 编程语言包没有下载成功")
    static let cancel = Words("Cancel", "取消"), retry = Words("Retry", "重试")
    static let ways = ["whole", "broken", "cancelled"]

    static func told(_ place: String, _ language: String) throws -> [String] {
        let told = try Names.runs.redesign.get()
        try #require(told.places(Names.at, language).contains("code.\(place)"), "\(language), \(place): nothing told")
        return told.texts(Names.at, language, "code.\(place)")
    }

    static func shown(_ place: String, _ language: String) throws -> [Item] {
        try told("\(place).shown", language).compactMap { line in
            let parts = line.components(separatedBy: "\u{1F}")
            guard parts.count >= 3, let height = Int(parts[1]) else { return nil }
            return Item(role: parts[0], height: height, text: parts[2...].joined(separator: "\u{1F}"))
        }
    }

    static func has(_ words: Words, _ items: [Item], _ language: String) -> Bool { items.contains { $0.text.contains(words.text(language)) } }

    static func nearThePicker(_ items: [Item], _ language: String) throws -> [Item] {
        let top = try #require(items.first { $0.role == "AXStaticText" && $0.text == picker.text(language) }, "no Coding language row: \(items)")
        let bottom = try #require(items.first { $0.text == installed.text(language) }, "no Installed Coding Languages title: \(items)")
        try #require(top.height > bottom.height, "the picker isn't above the installed languages")
        return items.filter { $0.height < top.height && $0.height > bottom.height }
    }

    static func showsTheDownload(_ place: String, _ language: String) throws {
        let near = try nearThePicker(try shown(place, language), language)
        #expect(has(downloading, near, language), "\(place): no download near the picker: \(near)")
        #expect(near.contains { $0.text == "50%" }, "\(place): no share near the picker: \(near)")
        #expect(near.contains { $0.role == "AXProgressIndicator" }, "\(place): no progress bar near the picker: \(near)")
        #expect(near.contains { $0.role == "AXButton" && $0.text == cancel.text(language) }, "\(place): no Cancel near the picker: \(near)")
        #expect(!has(failed, near, language), "\(place): \(near)")
    }

    static func showsNoDownload(_ place: String, _ language: String) throws {
        let items = try shown(place, language)
        for words in [downloading, failed] { #expect(!has(words, items, language), "\(place): \(items)") }
        for words in [cancel, retry] {
            #expect(!items.contains { $0.role == "AXButton" && $0.text == words.text(language) }, "\(place): still a \(words.english) button")
        }
    }

    @Test(arguments: ways, Names.languages)
    func theOldLanguageStaysChosenWhileTheNewOnesPackDownloads(_ way: String, _ language: String) throws {
        #expect(try Self.told("\(way).before.chosen", language) == ["python", "Python"])
        try Self.showsNoDownload("\(way).before", language)
        #expect(try Self.told("\(way).during.chosen", language) == ["python", "Python"])
    }

    @Test(arguments: ways, Names.languages)
    func thePageShowsTheProgressWithCancelNearThePicker(_ way: String, _ language: String) throws {
        try Self.showsTheDownload("\(way).during", language)
    }

    @Test(arguments: Names.languages)
    func theNewLanguageIsChosenOnceItsPackIsThere(_ language: String) throws {
        #expect(try Self.told("whole.after.chosen", language) == ["go", "Go"])
        try Self.showsNoDownload("whole.after", language)
    }

    @Test(arguments: Names.languages)
    func aFailureKeepsTheOldLanguageAndSaysWhyWithRetryNearThePicker(_ language: String) throws {
        #expect(try Self.told("broken.after.chosen", language) == ["python", "Python"])
        let near = try Self.nearThePicker(try Self.shown("broken.after", language), language)
        #expect(Self.has(Self.failed, near, language), "no failure near the picker: \(near)")
        #expect(near.contains { $0.text.contains("packs.test") }, "no reason near the picker: \(near)")
        #expect(near.contains { $0.role == "AXButton" && $0.text == Self.retry.text(language) }, "no Retry near the picker: \(near)")
        #expect(!Self.has(Self.downloading, near, language), "still downloading: \(near)")
    }

    @Test(arguments: Names.languages)
    func retryDownloadsItAgainOnTheSamePage(_ language: String) throws {
        #expect(try Self.told("broken.retrying.chosen", language) == ["python", "Python"])
        try Self.showsTheDownload("broken.retrying", language)
        #expect(try Self.told("broken.retried.chosen", language) == ["go", "Go"])
        try Self.showsNoDownload("broken.retried", language)
    }

    @Test(arguments: Names.languages)
    func cancelKeepsTheOldLanguage(_ language: String) throws {
        #expect(try Self.told("cancelled.after.chosen", language) == ["python", "Python"])
        try Self.showsNoDownload("cancelled.after", language)
    }

    @Test(arguments: ["tall", "small"], Names.languages)
    func theSearchResultForCodeRingsThePickerOrTheInstalledTitle(_ size: String, _ language: String) throws {
        for (name, ringed, other) in [("input", Self.picker, Self.installed), ("noInput", Self.installed, Self.picker)] {
            let place = "\(name).\(size)"
            #expect(try Found.list("code.\(place).before.edges", language).isEmpty, "\(place): a ring before the result was chosen")
            let page = try Self.told("\(place).page", language)
            #expect(!page.contains { $0.hasPrefix("no button") }, "\(place): the search offers no Code: \(page)")
            let row = Found.Page(name: "code", rows: [("found", ringed), ("other", other)])
            try Found.onlyRings("found", of: row, at: place, language)
        }
    }
}
