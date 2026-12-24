import AllInOneIMECore
import AllInOneIMEMac
import Carbon
import Foundation

enum NotesBridge {
    static let folderName = "AllInOneIME"
    static let appleEventTimeout = 30

    struct Note: Equatable, Sendable {
        let id: String
        let title: String
        let modified: Date
    }

    enum NotesError: Error, Equatable {
        case notPermitted
        case failed(number: Int)
    }

    @discardableResult
    static func save(_ text: String) async throws -> String {
        try await run(saveScript, [folderName, html(text)]) { $0.stringValue ?? "" }
    }

    static func recent(limit: Int = 10) async throws -> [Note]? {
        try await run(recentScript, [folderName]) { result in
            NotesFormat.entries(from: result, limit: limit)?.map { Note(id: $0.id, title: $0.title, modified: $0.modified) }
        }
    }

    static func show(id: String) async throws {
        try await run(showScript, [id]) { _ in () }
    }

    static func html(_ text: String) -> String { NotesFormat.html(text) }

    private static let saveScript = """
        on run argv
            set folderName to item 1 of argv
            with timeout of \(appleEventTimeout) seconds
                tell application "Notes"
                    set theAccount to default account
                    if not (exists folder folderName of theAccount) then
                        make new folder at theAccount with properties {name:folderName}
                    end if
                    set theNote to make new note at folder folderName of theAccount with properties {body:item 2 of argv}
                    return id of theNote
                end tell
            end timeout
        end run
        """

    private static let recentScript = """
        on run argv
            set folderName to item 1 of argv
            with timeout of \(appleEventTimeout) seconds
                tell application "Notes"
                    set theAccount to default account
                    if not (exists folder folderName of theAccount) then return missing value
                    tell folder folderName of theAccount
                        return {id of every note, name of every note, modification date of every note}
                    end tell
                end tell
            end timeout
        end run
        """

    private static let showScript = """
        on run argv
            with timeout of \(appleEventTimeout) seconds
                tell application "Notes"
                    show note id (item 1 of argv)
                    activate
                end tell
            end timeout
        end run
        """

    static var scripts: [String] { [saveScript, recentScript, showScript] }

    private static let queue = DispatchQueue(label: "AllInOneIME.notes", qos: .userInitiated)

    static func run<T: Sendable>(_ source: String, _ arguments: [String],
                                 read: @escaping @Sendable (NSAppleEventDescriptor) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try read(execute(source, arguments)) }) }
        }
    }

    private static func execute(_ source: String, _ arguments: [String]) throws -> NSAppleEventDescriptor {
        guard let script = NSAppleScript(source: source) else { throw NotesError.failed(number: 0) }
        let argv = NSAppleEventDescriptor.list()
        for (index, argument) in arguments.enumerated() {
            argv.insert(NSAppleEventDescriptor(string: argument), at: index + 1)
        }
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
                                           targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
                                           transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(argv, forKeyword: AEKeyword(keyDirectObject))
        var error: NSDictionary?
        let result = script.executeAppleEvent(event, error: &error)
        if let error {
            let number = error[NSAppleScript.errorNumber] as? Int ?? 0
            if number == Int(errAEEventNotPermitted) || number == Int(errAEEventWouldRequireUserConsent) {
                throw NotesError.notPermitted
            }
            throw NotesError.failed(number: number)
        }
        return result
    }
}

extension NotesBridge.NotesError: InterfaceDescribedError {
    var interfaceDescription: String? {
        switch self {
        case .notPermitted:
            return tr("没有权限控制「备忘录」：在 系统设置 → 隐私与安全性 → 自动化 里允许 AllInOneIME",
                      "Not allowed to control Notes: allow AllInOneIME in System Settings → Privacy & Security → Automation")
        case let .failed(number):
            return tr("没有存到备忘录（错误 \(number)）", "Not saved to Notes (error \(number))")
        }
    }
}
