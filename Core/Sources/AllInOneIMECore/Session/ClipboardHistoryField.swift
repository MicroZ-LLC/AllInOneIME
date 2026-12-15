import Foundation

/// Clipboard history in one text field's session (Session/ClipboardHistory.swift, where the seam is described): the panel
/// ⌃V shows, its rows (texts and images), what is typed to filter them, the row chosen and those selected with ⇧↓ ⇧↑, what
/// goes in.
struct ClipboardHistoryField {
    /// A row of the panel.
    enum Row: Equatable {
        /// An image's row (on the clipboard, or kept).
        var isImage: Bool {
            switch self {
            case .image, .keptImage: return true
            case .text, .permission: return false
            }
        }

        /// A text, copied at `copiedAt` (nil: the clipboard's, which the history doesn't have).
        case text(String, copiedAt: Date?)
        /// An image on the clipboard (a screenshot) the history doesn't have (it isn't recording, or it wasn't kept).
        case image
        /// An image the history kept, copied at `copiedAt` (0.6.8.2).
        case keptImage(ClipboardHistoryImage, copiedAt: Date)
        /// How to keep a history (`ClipboardHistoryState.notAllowed`).
        case permission
    }

    /// The reads of the clipboard ⌃V asked for, counted (their ids are below 0), and the one awaited, with whether a
    /// command's text takes the row.
    var reads = 0
    var reading: (id: Int, command: Bool)?
    /// The rows shown, newest first: those the filter keeps (`all` without one); the chosen one (drawn selected), and where
    /// ⇧↓ ⇧↑ started (nil: the chosen row alone), among them.
    var rows: [Row] = []
    /// All the rows the panel opened with.
    var all: [Row] = []
    var chosen = 0
    var anchor: Int?
    /// The first row shown (a page of `ListPage.size` at a time, as a command's list).
    var top = 0
    /// What is typed to filter the rows (0.7.3, `InputSession.clipboardFilters`; "": none), and what each of `all` is found
    /// by (`ClipboardFilter.key`), worked out on the first key that filters. A longer history's (not
    /// `ClipboardFilter.filtersAtOnce`) off the session's thread from when the panel opens (`index`), the rows each
    /// filter keeps found there too: the filter `rows` were found by (`found`) is the one before until they are in, and
    /// ⏎ or Tab pressed meanwhile puts in the first of them once they are (`putOnFound`), the keys that type typed after
    /// it held until then (`held`, with what the field said with each), to follow it in the order typed.
    var filter = ""
    var keys: [ClipboardFilter.Key?]?
    var index: ClipboardFilter.Index?
    var found = ""
    var putOnFound = false
    var held: [(event: KeyEvent, context: FieldContext)] = []
    /// The panel shows the rows; a command's text takes the row (else it goes into the field); the first showing on
    /// this device (its footer says where the history is kept); ⌃V can go to the app for the image row, as the shell
    /// said when the panel opened (asked again on ⏎).
    var shown = false
    var command = false
    var first = false
    var passesPasteKey = false
}
