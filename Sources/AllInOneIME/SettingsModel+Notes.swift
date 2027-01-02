import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsModel {
    func refreshNotionToken() {
        guard persists, Self.looksUpKeys else {
            notionTokenSource = APIKeys.Source.none
            return
        }
        notionTokenSource = APIKeys.source(account: NotionAPI.keyAccount, variables: [])
        notionTokenEnding = APIKeys.keyEnding(account: NotionAPI.keyAccount)
    }

    func refreshNotionTokenInBackground() {
        guard persists, Self.looksUpKeys else { return refreshNotionToken() }
        Task { [weak self] in
            let (source, ending) = await Task.detached(priority: .userInitiated) {
                (APIKeys.source(account: NotionAPI.keyAccount, variables: []), APIKeys.keyEnding(account: NotionAPI.keyAccount))
            }.value
            self?.notionTokenSource = source
            self?.notionTokenEnding = ending
        }
    }

    var notionTokenState: KeyState { KeyState(notionTokenSource, ending: notionTokenEnding) }

    func saveNotionToken(_ token: String) {
        guard persists, !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        notionTokenError = store.saveNotionToken(token)
        notesTestStatus = .idle
        refreshNotionToken()
    }

    func removeNotionToken() {
        guard persists else { return }
        notionTokenError = store.removeNotionToken()
        notesTestStatus = .idle
        refreshNotionToken()
    }

    func setNotesDestination(_ destination: NoteSettings.Destination) {
        let changed = store.setNotesDestination(destination) { pickNotesFolder(nil).map(Self.notesPath) }
        if changed { notesTestStatus = .idle }
    }

    func chooseNotesFolder() {
        guard let url = pickNotesFolder(config.notes.folderURL) else { return }
        store.setNotesFolder(Self.notesPath(url))
    }

    static func notesPath(_ url: URL) -> String { (url.path as NSString).abbreviatingWithTildeInPath }

    func refreshNotesFolder() {
        notesFolderLook += 1
        let look = notesFolderLook
        guard config.notes.destination == .folder, let folder = config.notes.folderURL else {
            notesFolderMissing = false
            return
        }
        Task { [weak self] in
            let missing = await Task.detached(priority: .utility) { () -> Bool in
                var isDirectory: ObjCBool = false
                return !(FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) && isDirectory.boolValue)
            }.value
            guard let self, look == self.notesFolderLook else { return }
            self.notesFolderMissing = missing
        }
    }

    static func askForNotesFolder(_ current: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = current
        return panel.runModal() == .OK ? panel.url : nil
    }

    func testNotes() {
        notesTestTask?.cancel()
        notesTestStatus = .running
        let link = notionLink.trimmingCharacters(in: .whitespacesAndNewlines)
        let (kept, session) = (config.notes.notion, NoteSaving.notionSession)
        notesTestTask = Task { [weak self] in
            do {
                let target = try await SettingsStore.resolveNotion(link: link, kept: kept, session: session)
                guard let self, !Task.isCancelled else { return }
                self.store.useNotion(target)
                self.notionLink = ""
                self.notesTestStatus = .passed(target.label(language: UIText.language))
            } catch {
                guard !Task.isCancelled else { return }
                self?.notesTestStatus = .failed(UIText.describe(error))
            }
        }
    }
}
