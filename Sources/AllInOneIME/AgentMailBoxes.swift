import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct AgentMailBoxes: Sendable {
    private struct Mail: Sendable {
        let field: FieldIdentity
        let app: String
        let pane: AgentPane
        var asked: AgentMailText?
        var timesUnread = 0
    }

    private static let mostTimesUnread = 2
    private var mails: [Mail] = []

    var isEmpty: Bool { mails.isEmpty }

    mutating func pane(of field: FieldIdentity, in app: String) -> AgentPane {
        if let mail = mails.first(where: { $0.field == field }) { return mail.pane }
        let mail = Mail(field: field, app: app, pane: .box(UUID()))
        mails.append(mail)
        return mail.pane
    }

    mutating func wasAsked(in field: FieldIdentity, with text: AgentMailText) -> AgentMailText? {
        guard let index = mails.firstIndex(where: { $0.field == field }) else { return nil }
        defer { mails[index].asked = text }
        return mails[index].asked
    }

    mutating func keep(only fields: [FieldIdentity]) { mails.removeAll { !fields.contains($0.field) } }

    mutating func gone(from app: String, seen: [FieldIdentity]) -> [FieldIdentity] {
        for index in mails.indices where mails[index].app == app {
            mails[index].timesUnread = seen.contains(mails[index].field) ? 0 : mails[index].timesUnread + 1
        }
        return mails.filter { $0.timesUnread >= Self.mostTimesUnread }.map(\.field)
    }

    func holds(_ field: FieldIdentity) -> Bool { mails.contains { $0.field == field } }

    func told(_ read: AgentField, in field: FieldIdentity) -> AgentField {
        guard let mail = mails.first(where: { $0.field == field }) else { return read }
        var told = read
        told.pane = mail.pane
        told.text = read.text.flatMap { mail.asked?.told($0, selected: read.selected) }
        return told
    }
}

extension AgentFieldReaders {
    private static let timeToSettle: Duration = .milliseconds(300)
    private static let mostReadsToSettle = 5

    func with(_ mails: AgentMailBoxes) -> AgentFieldReaders {
        guard !mails.isEmpty else { return self }
        let plain = self
        var readers = self
        readers.read = { field, app, inFront in plain.read(field, app, inFront).map { mails.told($0, in: field) } }
        readers.text = { field in
            mails.holds(field) ? plain.read(field, "", false).flatMap { mails.told($0, in: field).text } : plain.text(field)
        }
        readers.written = { draft, field in mails.holds(field) ? draft : plain.written(draft, field) }
        readers.write = { draft, field in mails.holds(field) ? plain.insert(draft, field) : plain.write(draft, field) }
        return readers
    }

    @MainActor
    func settledText(of field: FieldIdentity, in app: String, isUntouched: @MainActor () -> Bool) async -> AgentMailText? {
        var (first, last): (AgentMailText?, AgentMailText?) = (nil, nil)
        for _ in 0..<Self.mostReadsToSettle {
            let now = await Task.detached(priority: .userInitiated) { takesLines(field) ? read(field, app, false) : nil }.value
            guard let now, !now.secure, let text = now.text, let told = AgentMailText(text, selected: now.selected) else { return nil }
            first = first ?? told
            if told == last { return told == first || isUntouched() ? told : nil }
            last = told
            try? await Task.sleep(for: Self.timeToSettle)
        }
        return nil
    }
}
