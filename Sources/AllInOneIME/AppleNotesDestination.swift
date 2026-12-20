import AllInOneIMECore
import Foundation

struct AppleNotesDestination: NoteDestination {
    let name: String
    var leavesDevice: Bool { false }

    @MainActor init() {
        name = tr("备忘录", "Notes")
    }

    func save(_ draft: NoteDraft) async throws -> SavedNoteRef {
        let id = try await NotesBridge.save(draft.text)
        return SavedNoteRef(id: id.isEmpty ? nil : id, title: NotesFormat.title(of: draft.text))
    }

    func check() async throws -> String { name }
}

enum NoteSaving {
    @MainActor static var notionSession: URLSession = NotionAPI.session

    @MainActor static func destination(_ settings: NoteSettings) -> any NoteDestination {
        NoteDestinations.make(settings, system: AppleNotesDestination(), session: notionSession)
    }
}
