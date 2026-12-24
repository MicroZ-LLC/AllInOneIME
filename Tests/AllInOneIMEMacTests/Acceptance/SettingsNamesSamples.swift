enum SettingsNamesSamples {
    static let swift = #"""

@MainActor
enum NamesSamples {
    static let home = URL(fileURLWithPath: testHome)
    static let source = ExtensionSource(url: "https://git.example.com/team/tools.git", branch: "main")

    static let commands = [
        CustomCommand(name: "weekly", type: .prompt, summary: "Turn my notes into a weekly report", prompt: "Write a weekly report."),
        CustomCommand(name: "lunch", type: .link, summary: "Places nearby", url: "https://maps.example.com/?q={input}"),
        CustomCommand(name: "tickets", type: .suggestions, summary: "Open tickets", argv: ["~/bin/tickets"], prefix: "#"),
    ]

    static let installed: [InstalledPlugin] = read(installedJSON, as: [PluginManifest].self).map { manifest in
        InstalledPlugin(manifest: manifest, directory: home.appendingPathComponent("plugins/\(manifest.name)"), isLocal: manifest.name == "team")
    }

    static let entries: [PluginIndex.Entry] = read(entriesJSON, as: [PluginIndex.Entry].self)

    static let skipped: [PluginStore.Skipped] = {
        let folder = home.appendingPathComponent("broken-plugins")
        put("{", at: folder.appendingPathComponent("broken-plugin/plugin.json"))
        return PluginStore.load(from: folder).skipped
    }()

    static func read<Value: Decodable>(_ json: String, as type: [Value].Type) -> [Value] {
        do { return try JSONDecoder().decode(type, from: Data(json.utf8)) } catch { stop("a sample can't be read: \(error)") }
    }

    static func put(_ text: String, at url: URL) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        } catch { stop("\(url.lastPathComponent) can't be written: \(error)") }
    }

    static func extensions() {
        let folder = home.appendingPathComponent(".config/allinoneime/extensions")
        put("#!/bin/sh\n# @allinoneime.schemaVersion 1\n# @allinoneime.title Time stamp\necho hi\n",
            at: folder.appendingPathComponent("convert-timestamp.sh"))
        put("#!/bin/sh\n# @allinoneime.schemaVersion 1\n# @allinoneime.title Better words\necho hi\n", at: folder.appendingPathComponent("improve.sh"))
        put("""
            {"schemaVersion": 1, "name": "bookmarks", "title": "Bookmarks", "commands": [
              {"script": "bookmarks.sh", "name": "bm", "title": "My bookmarks", "output": "list",
               "completion": {"prefix": "bm.", "list": true, "refresh": "1h"}}],
             "snippets": [{"name": "addr", "text": "1 Example Street", "summary": "My address"}]}
            """, at: folder.appendingPathComponent("bookmarks/extension.json"))
        put("#!/bin/sh\necho hi\n", at: folder.appendingPathComponent("bookmarks/bookmarks.sh"))
        let clone = ExtensionSources.bundleFolder(for: source)
        put("""
            {"schemaVersion": 1, "name": "tools", "title": "Team tools", "commands": [
              {"script": "deploy.sh", "name": "deploy", "title": "Deploy the site", "output": "show"}],
             "snippets": [{"name": "sign", "text": "The team", "summary": "Our name"}]}
            """, at: clone.appendingPathComponent("extension.json"))
        put("#!/bin/sh\necho hi\n", at: clone.appendingPathComponent("deploy.sh"))
        let status = ExtensionSourceStatus(url: source.url, trusted: true, branch: "main", commit: String(repeating: "a1", count: 20))
        do {
            try ExtensionSourceStatus.save([source.url: status], to: ExtensionSources.directory.appendingPathComponent(ExtensionSources.statusFileName))
        } catch { stop("no status of the source: \(error)") }
        ExtensionSourceController.shared.show([source.url: status])
    }

    static let installedJSON = """
        [{"name": "calculator", "version": "1.0.0", "api": 1, "type": "script", "script": "index.js", "author": "AllInOneIME",
          "summary": {"en": "Calculator: offline", "zh": "计算器：本机离线"}, "category": "calculate",
          "sample": {"en": [["12 * 3", "12 * 3 = 36"]]}},
         {"name": "define", "version": "1.0.0", "api": 1, "type": "link", "url": "https://dictionary.example.com/search?q={input}",
          "author": "AllInOneIME", "summary": {"en": "Dictionary: look up a word", "zh": "查词典：在网页词典里查"}, "category": "lookup",
          "sample": {"en": [["serendipity"]]}},
         {"name": "stock", "version": "1.0.0", "api": 1, "type": "script", "script": "index.js", "hosts": ["quotes.example.com"],
          "author": "AllInOneIME", "summary": {"en": "Stock quotes: a symbol becomes its price", "zh": "股票行情：代码换成现价"},
          "category": "lookup", "sample": {"en": [["AAPL", "AAPL 201.50"]]}},
         {"name": "people", "version": "1.0.0", "api": 1, "type": "script", "script": "index.js", "author": "Example",
          "summary": {"en": "People: like @define, mail help@example.com for access", "zh": "通讯录：和 @define 一样查，申请权限写信到 help@example.com"}},
         {"name": "projects", "version": "1.0.0", "api": 1, "type": "script", "script": "index.js", "author": "Example",
          "summary": {"en": "Projects: their tickets", "zh": "项目：里面的工单"},
          "completions": [{"name": "tickets", "title": "Tickets", "prefix": "PROJ-", "list": true, "insert": {"default": "{match}"}}]},
         {"name": "team", "version": "0.1.0", "api": 1, "type": "script", "script": "index.js",
          "summary": {"en": "Team lookup: who is on call", "zh": "值班表：今天谁值班"}}]
        """

    static let entriesJSON = """
        [{"name": "xe", "version": "1.0.0", "api": 1, "type": "script", "hosts": ["open.er-api.com"], "author": "AllInOneIME",
          "summary": {"en": "Currency: live rates", "zh": "汇率换算：实时汇率"}, "category": "lookup", "base": "xe/", "files": {},
          "sample": {"en": [["100 USD CNY", "100 USD = 670.69 CNY"]]}},
         {"name": "rates", "version": "1.0.0", "api": 1, "type": "script", "hosts": ["rates.example.com"], "author": "Example",
          "summary": {"en": "Rates: like @stock, questions to help@example.com", "zh": "汇率：和 @stock 一样，问题写信到 help@example.com"},
          "category": "lookup", "base": "rates/", "files": {}},
         {"name": "calculator", "version": "1.1.0", "api": 1, "type": "script", "author": "AllInOneIME",
          "summary": {"en": "Calculator: offline", "zh": "计算器：本机离线"}, "category": "calculate", "base": "calculator/", "files": {}}]
        """
}

"""#
}
