import AllInOneIMECore
import AllInOneIMEMac
import Contacts
import Foundation

enum ContactBook {
    enum Lookup {
        case contacts([Contact])
        case denied
    }

    private static let lock = NSLock()
    private static var book: (at: Date, contacts: [Contact])?
    private static var reading = false
    static let maxAge: TimeInterval = 60
    static let authorizationTimeout: TimeInterval =
        ProcessInfo.processInfo.environment["ALLINONEIME_CONTACTS_AUTH_TIMEOUT"]
        .flatMap(TimeInterval.init).flatMap { $0 > 0 ? $0 : nil } ?? 60

    static func load() async -> Lookup {
        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
            let granted = await requestAccess(within: authorizationTimeout)
            log.notice("@imessage: Contacts access \(granted ? "allowed" : "denied or not answered", privacy: .public)")
            guard granted else { return .denied }
        }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: loadNow())
            }
        }
    }

    private static func requestAccess(within seconds: TimeInterval) async -> Bool {
        let waiting = Locked<CheckedContinuation<Bool, Never>?>(initialState: nil)
        @Sendable func answer(_ granted: Bool) {
            let continuation = waiting.withLock { waiting -> CheckedContinuation<Bool, Never>? in
                defer { waiting = nil }
                return waiting
            }
            continuation?.resume(returning: granted)
        }
        return await withCheckedContinuation { continuation in
            waiting.withLock { $0 = continuation }
            CNContactStore().requestAccess(for: .contacts) { granted, _ in answer(granted) }
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { answer(false) }
        }
    }

    static func cached() -> [Contact]? {
        guard lock.try() else { return nil }
        defer { lock.unlock() }
        guard let book else { return nil }
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if Date().timeIntervalSince(book.at) >= maxAge, !reading, status != .notDetermined, status != .denied, status != .restricted {
            reading = true
            DispatchQueue.global(qos: .utility).async {
                _ = loadNow(fresh: true)
                lock.withLock { reading = false }
            }
        }
        return book.contacts
    }

    private static func loadNow(fresh: Bool = false) -> Lookup {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .notDetermined, .denied, .restricted:
            return .denied
        default:
            break
        }
        if !fresh, let book = lock.withLock({ book }), Date().timeIntervalSince(book.at) < maxAge { return .contacts(book.contacts) }
        let keys =
            [
                CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactOrganizationNameKey,
                CNContactPhoneNumbersKey, CNContactEmailAddressesKey,
            ] as [CNKeyDescriptor]
        var contacts: [Contact] = []
        do {
            try CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { card, _ in
                let handles = card.phoneNumbers.map(\.value.stringValue) + card.emailAddresses.map { $0.value as String }
                guard !handles.isEmpty else { return }
                let name = Contact.displayName(
                    given: card.givenName, family: card.familyName, nickname: card.nickname,
                    organization: card.organizationName)
                contacts.append(Contact(name: name, otherNames: [card.nickname, card.organizationName], handles: handles))
            }
        } catch {
            log.error("@imessage: reading Contacts failed: \((error as NSError).code, privacy: .public)")
            return .denied
        }
        log.notice("@imessage: \(contacts.count, privacy: .public) contacts with a phone number or email")
        lock.withLock { book = (Date(), contacts) }
        return .contacts(contacts)
    }
}

enum RecentRecipients {
    private static let key = "recentMessageHandles"

    static var handles: [String] {
        get { UserDefaults.standard.stringArray(forKey: key) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

struct AppleScriptMessageSender: MessageSender {
    static let messagesApp = "/System/Applications/Messages.app"

    func send(_ text: String, to recipient: Recipient) async throws {
        guard FileManager.default.fileExists(atPath: Self.messagesApp) else { throw MessageSendError.appMissing }
        let arguments = MessageScript.osascriptArguments(handle: recipient.handle, text: text)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try Self.run(arguments) })
            }
        }
    }

    private static func run(_ arguments: [String]) throws {
        let result: ProcessOutput.Result
        do {
            result = try Osascript.run(arguments, input: Data(MessageScript.iMessage.utf8))
        } catch is ProcessOutput.TimedOut {
            log.error("@imessage: Messages didn't answer within \(Osascript.timeout, privacy: .public) s")
            throw MessageSendError.failed(code: -1712)
        }
        guard result.status != 0 else { return }
        let message = String(decoding: result.errors, as: UTF8.self)
        throw MessageSendError.from(osascriptError: message.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
