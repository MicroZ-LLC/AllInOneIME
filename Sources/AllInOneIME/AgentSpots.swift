import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct AgentSpot: Sendable {
    let app: String
    var pane = AgentPane.unknown
    var field: FieldIdentity?
    var surroundings: AgentSpotAccess.Surroundings?
}

struct AgentSpotReaders: Sendable {
    var frontmost: @MainActor @Sendable () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    var surroundings: @Sendable (AgentSpot) -> AgentSpotAccess.Surroundings? = { AgentSpotAccess.surroundings(of: $0) }
    var isOnScreen: @Sendable (AgentSpot) -> Bool = { AgentSpotAccess.isOnScreen($0) }
    var openLink: @MainActor @Sendable (URL, _ done: @escaping @MainActor @Sendable (Bool) -> Void) -> Void = { link, done in
        NSWorkspace.shared.openWithoutWaiting(link, failed: { done(false) }, opened: { done(true) })
    }
    var openApp: @MainActor @Sendable (_ app: String, _ done: @escaping @MainActor @Sendable (Bool) -> Void) -> Void = { app, done in
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) else { return done(false) }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            let opened = error == nil
            Task { @MainActor in done(opened) }
        }
    }
    var goBack: @Sendable (AgentSpot, _ clicked: TimeInterval) async -> AgentSpotAccess.Reached = {
        await AgentSpotAccess.goBack(to: $0, clicked: $1)
    }
    var load: @MainActor @Sendable () -> Data? = { UserDefaults.standard.data(forKey: AgentSpots.key) }
    var store: @MainActor @Sendable (Data) -> Void = { UserDefaults.standard.set($0, forKey: AgentSpots.key) }
}

@MainActor
final class AgentSpots {
    static let shared = AgentSpots(AgentSpotReaders())
    nonisolated static let key = "agentSpots"

    private struct Marked {
        let id: String
        let spot: AgentSpot
    }

    private struct Kept: Codable {
        let id: String
        let app: String
        let pane: AgentPane
    }

    private struct Read: Decodable {
        let kept: Kept?

        init(from decoder: any Decoder) throws { kept = try? Kept(from: decoder) }
    }

    private let readers: AgentSpotReaders
    private var marked: [Marked]

    init(_ readers: AgentSpotReaders) {
        self.readers = readers
        let read = readers.load().flatMap { try? JSONDecoder().decode([Read].self, from: $0) } ?? []
        marked = read.compactMap(\.kept).map { Marked(id: $0.id, spot: AgentSpot(app: $0.app, pane: $0.pane)) }
    }

    var ids: Set<String> { Set(marked.map(\.id)) }

    func app(of id: String) -> String? { spot(of: id)?.app }

    private func spot(of id: String) -> AgentSpot? { marked.last { $0.id == id }?.spot }

    func mark(typedBy controller: AllInOneIMEInputController?) -> @Sendable (_ id: String) -> Void {
        guard let app = controller?.activeApp ?? readers.frontmost(), !FocusedField.isOwn(app: app) else { return { _ in } }
        let typedIn = controller.flatMap { DraftKeeper.shared.elementTypedIn(by: $0) }
        return mark(AgentSpot(app: app, pane: typedIn?.pane ?? .unknown, field: typedIn?.identity))
    }

    func mark(_ spot: AgentSpot) -> @Sendable (_ id: String) -> Void {
        let read = readers.surroundings
        let surroundings = Task.detached(priority: .userInitiated) { read(spot) }
        return { id in
            Task { @MainActor in
                var spot = spot
                spot.surroundings = await surroundings.value
                self.keep(spot, for: id)
            }
        }
    }

    private func keep(_ spot: AgentSpot, for id: String) {
        marked = (marked.filter { $0.id != id } + [Marked(id: id, spot: spot)]).suffix(AgentTaskList.limit)
        let kept = marked.map { Kept(id: $0.id, app: $0.spot.app, pane: $0.spot.pane) }
        if let data = try? JSONEncoder().encode(kept) { readers.store(data) }
        NotificationCenter.default.post(name: .allInOneIMEAgentSpotsChanged, object: self)
    }

    func goBack(to id: String, otherwise: @escaping @MainActor @Sendable () -> Void) {
        guard let spot = spot(of: id) else { return otherwise() }
        guard let chat = spot.pane.link else { return readers.openApp(spot.app, going(to: spot, id, otherwise)) }
        let isOnScreen = readers.isOnScreen
        let (still, anew) = (going(to: spot, id, otherwise), going(to: AgentSpot(app: spot.app, pane: spot.pane, field: spot.field), id, otherwise))
        Task {
            let onScreen = await Task.detached(priority: .userInitiated) { isOnScreen(spot) }.value
            if onScreen { self.readers.openApp(spot.app, still) } else { self.readers.openLink(chat, anew) }
        }
    }

    private func going(to spot: AgentSpot, _ id: String,
                       _ otherwise: @escaping @MainActor @Sendable () -> Void) -> @MainActor @Sendable (_ opened: Bool) -> Void {
        let (goBack, clicked) = (readers.goBack, ProcessInfo.processInfo.systemUptime)
        return { opened in
            guard opened else { return otherwise() }
            Task.detached(priority: .userInitiated) {
                let reached = await goBack(spot, clicked)
                log.notice("background task \(id, privacy: .public): a click led back to its \(reached.rawValue, privacy: .public)")
            }
        }
    }
}
