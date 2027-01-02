import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension SettingsModel {
    var jargonPath: String { (config.jargonURL.path as NSString).abbreviatingWithTildeInPath }

    func refreshJargon() {
        let url = config.jargonURL
        jargonExists = FileManager.default.fileExists(atPath: url.path)
        jargonCount = jargonExists ? JargonLibrary.load(from: url).count : 0
    }

    func refreshJargonInBackground() {
        let url = config.jargonURL
        Task { [weak self] in
            let (exists, count) = await Task.detached(priority: .userInitiated) { () -> (Bool, Int) in
                let exists = FileManager.default.fileExists(atPath: url.path)
                return (exists, exists ? JargonLibrary.load(from: url).count : 0)
            }.value
            guard let self, self.config.jargonURL == url else { return }
            (self.jargonExists, self.jargonCount) = (exists, count)
        }
    }

    func chooseJargonFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .tabSeparatedText] + [UTType(filenameExtension: "md")].compactMap { $0 }
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = config.jargonURL.deletingLastPathComponent()
        panel.message = tr("选择你的黑话库：文本文件，每行一个词，可以加解释",
                           "Choose your jargon list: a text file, one term per line, optionally with its meaning")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        config.jargonFile = (url.path as NSString).abbreviatingWithTildeInPath
        save()
        refreshJargon()
    }

    func openJargonFile() {
        let url = config.jargonURL
        if !FileManager.default.fileExists(atPath: url.path) {
            guard persists else { return }
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(JargonLibrary.template.utf8).write(to: url, options: .withoutOverwriting)
            } catch {
                store.showSaveError(tr("无法创建黑话库：", "Couldn't create the jargon list: ") + error.localizedDescription)
                return
            }
        }
        NSWorkspace.shared.openWithoutWaiting(url)
        refreshJargon()
    }
}
