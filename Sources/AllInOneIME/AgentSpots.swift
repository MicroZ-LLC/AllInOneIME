import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import os

struct AgentSpot: Sendable {
    let app: String
    var pane = AgentPane.unknown
    var field: FieldIdentity?
    var surroundings: AgentSpotAccess.Surroundings?
}

struct AgentSpotReaders: Sendable {
    var frontmost: @MainActor @Sendable () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    var isStillInItsChat: @Sendable (AgentSpot) -> Bool = { AgentSpotAccess.isStillInItsChat($0) }
    var surroundings: @Sendable (AgentSpot) -> AgentSpotAccess.Surroundings? = { AgentSpotAccess.surroundings(of: $0) }
    var isOnScreen: @Sendable (AgentSpot) -> Bool = { AgentSpotAccess.isOnScreen($0) }
    var openLink: @MainActor @Sendable (URL, _ app: String, _ done: @escaping @MainActor @Sendable (Bool) -> Void) -> Void = { link, app, done in
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) else { return done(false) }
        NSWorkspace.shared.openWithoutWaiting(link, in: url, failed: { done(false) }, opened: { done(true) })
    }
    var openApp: @MainActor @Sendable (_ app: String, _ done: @escaping @MainActor @Sendable (Bool) -> Void) -> Void = { app, done in
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) else { return done(false) }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            let opened = error == nil
            Task { @MainActor in done(opened) }
        }
    }
    var lastInput: @Sendable () -> (key: TimeInterval, press: TimeInterval) = { (RecentInput.shared.last(.key), RecentInput.shared.last(.press)) }
    var watchPresses: @MainActor @Sendable (_ note: @escaping AgentSpotVisit.Press) -> @MainActor @Sendable () -> Void = { AgentSpotVisit.watchPresses($0) }
    var goBack: @Sendable (AgentSpot, AgentSpotVisit, _ arrived: @Sendable (_ isInField: Bool) -> Void) async -> AgentSpotAccess.Reached = {
        await AgentSpotAccess.goBack(to: $0, on: $1, arrived: $2)
    }
    var showResult: @MainActor @Sendable (@escaping AgentSpots.ResultNow, AgentSpot, AgentSpotVisit) async -> Void = { result, spot, visit in
        await AgentResultAtCaret.show(result, in: spot.app, where: { AgentSpotAccess.isInItsChat(spot) }, unless: { visit.isOver })
    }
    var hideResult: @MainActor @Sendable () -> Void = { AgentResultAtCaret.hide() }
    var load: @MainActor @Sendable () -> Data? = { UserDefaults.standard.data(forKey: AgentSpots.key) }
    var store: @MainActor @Sendable (Data) -> Void = { UserDefaults.standard.set($0, forKey: AgentSpots.key) }
}

@MainActor
final class AgentSpots {
    typealias ResultNow = @MainActor @Sendable () async -> AgentResult?
    typealias Look = @MainActor @Sendable (_ asked: TimeInterval) async -> Found

    struct Found: Sendable {
        var result: AgentResult?
        var goesOnInTerminal: Bool?
    }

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
    private var visit: AgentSpotVisit?
    private var hidden: [(id: String, values: Redaction)] = []

    init(_ readers: AgentSpotReaders) {
        self.readers = readers
        let read = readers.load().flatMap { try? JSONDecoder().decode([Read].self, from: $0) } ?? []
        marked = read.compactMap(\.kept).map { Marked(id: $0.id, spot: AgentSpot(app: $0.app, pane: $0.pane)) }
    }

    var ids: Set<String> { Set(marked.map(\.id)) }

    func app(of id: String) -> String? { spot(of: id)?.app }

    private func spot(of id: String) -> AgentSpot? { marked.last { $0.id == id }?.spot }

    func keep(_ values: Redaction, hiddenFrom id: String) {
        hidden = (hidden.filter { $0.id != id } + [(id: id, values: values)]).suffix(AgentTaskList.limit)
    }

    func restore(_ reply: String, of id: String) -> String { hidden.last { $0.id == id }?.values.restore(reply) ?? reply }

    func mark(typedBy controller: AllInOneIMEInputController?) -> @Sendable (_ id: String) -> Void {
        guard let app = controller?.activeApp ?? readers.frontmost(), !FocusedField.isOwn(app: app) else { return { _ in } }
        let typedIn = controller.flatMap { DraftKeeper.shared.elementTypedIn(by: $0) }
        return mark(AgentSpot(app: app, pane: typedIn?.pane ?? .unknown, field: typedIn?.identity))
    }

    func mark(_ spot: AgentSpot) -> @Sendable (_ id: String) -> Void {
        let (isStillInItsChat, surroundings) = (readers.isStillInItsChat, readers.surroundings)
        let seen = Task.detached(priority: .userInitiated) {
            var spot = spot
            if spot.pane != .unknown, !isStillInItsChat(spot) { spot.pane = .unknown }
            spot.surroundings = surroundings(spot)
            return spot
        }
        return { id in
            Task { @MainActor in self.keep(await seen.value, for: id) }
        }
    }

    private func keep(_ spot: AgentSpot, for id: String) {
        let all = marked.filter { $0.id != id } + [Marked(id: id, spot: spot)]
        marked = all.suffix(AgentTaskList.limit)
        let forgotten = Set(all.dropLast(AgentTaskList.limit).map(\.id))
        hidden.removeAll { forgotten.contains($0.id) }
        let kept = marked.map { Kept(id: $0.id, app: $0.spot.app, pane: $0.spot.pane) }
        if let data = try? JSONEncoder().encode(kept) { readers.store(data) }
        NotificationCenter.default.post(name: .allInOneIMEAgentSpotsChanged, object: self)
    }

    func goBack(to id: String, looking look: @escaping Look = { _ in Found() },
                otherwise: @escaping @MainActor @Sendable (_ visit: AgentSpotVisit) async -> Void) {
        let trip = Trip(id: id, visit: startVisit(), looking: look, otherwise: otherwise)
        guard let spot = spot(of: id) else { return trip.endElsewhere() }
        guard let chat = spot.pane.link else { return readers.openApp(spot.app, going(to: spot, on: trip)) }
        let isOnScreen = readers.isOnScreen
        Task {
            let onScreen = await Task.detached(priority: .userInitiated) { isOnScreen(spot) }.value
            guard !trip.visit.isOver else {
                log.notice("background task \(id, privacy: .public): used meanwhile, its chat isn't opened")
                return trip.visit.end()
            }
            if onScreen { return self.readers.openApp(spot.app, self.going(to: spot, on: trip)) }
            let anew = AgentSpot(app: spot.app, pane: spot.pane, field: spot.field)
            self.readers.openLink(chat, spot.app, self.going(to: anew, on: trip))
        }
    }

    func goElsewhere(_ going: @escaping @MainActor @Sendable (_ visit: AgentSpotVisit) async -> Void) {
        let visit = startVisit()
        Task {
            await going(visit)
            visit.end()
        }
    }

    private func startVisit() -> AgentSpotVisit {
        visit?.end()
        readers.hideResult()
        let started = AgentSpotVisit(readers)
        visit = started
        return started
    }

    @MainActor
    private final class Trip {
        let id: String
        let visit: AgentSpotVisit
        let onLeaving: Task<Found, Never>
        let otherwise: @MainActor @Sendable (_ visit: AgentSpotVisit) async -> Void
        var hasArrived = false
        private let look: Look
        private var lastLook: Task<Found, Never>

        init(id: String, visit: AgentSpotVisit, looking look: @escaping Look,
             otherwise: @escaping @MainActor @Sendable (_ visit: AgentSpotVisit) async -> Void) {
            let asked = ProcessInfo.processInfo.systemUptime
            (self.id, self.visit, self.look, self.otherwise) = (id, visit, look, otherwise)
            onLeaving = Task { await look(asked) }
            lastLook = onLeaving
        }

        func lookAgain() async -> Found {
            let (look, before, asked) = (look, lastLook, ProcessInfo.processInfo.systemUptime)
            let next = Task {
                _ = await before.value
                return await look(asked)
            }
            lastLook = next
            return await next.value
        }

        func endElsewhere() {
            Task {
                await otherwise(visit)
                visit.end()
            }
        }
    }

    private func resultNow(of trip: Trip, askedOnLeaving: Bool = false) async -> AgentResult? {
        let found = await trip.lookAgain()
        guard !trip.visit.isOver else { return nil }
        if found.goesOnInTerminal ?? askedOnLeaving { goElsewhere(trip.otherwise) }
        return found.result
    }

    private func going(to spot: AgentSpot, on trip: Trip) -> @MainActor @Sendable (_ opened: Bool) -> Void {
        let (goBack, showResult, visit) = (readers.goBack, readers.showResult, trip.visit)
        let showing = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)
        let resultNow: ResultNow = {
            trip.hasArrived = true
            return await self.resultNow(of: trip)
        }
        return { opened in
            guard opened else { return visit.isOver ? visit.end() : trip.endElsewhere() }
            let leaving = Task { if await trip.onLeaving.value.goesOnInTerminal == true { _ = await self.resultNow(of: trip, askedOnLeaving: true) } }
            Task.detached(priority: .userInitiated) {
                let reached = await goBack(spot, visit) { isInField in
                    guard isInField || spot.pane == .unknown else { return }
                    showing.withLock { shown in
                        let before = shown
                        shown = Task {
                            await before?.value
                            guard !visit.isOver else { return }
                            await showResult(resultNow, spot, visit)
                        }
                    }
                }
                await showing.withLock { $0 }?.value
                await leaving.value
                if await !trip.hasArrived, !visit.isOver { _ = await resultNow() }
                await visit.end()
                log.notice("background task \(trip.id, privacy: .public): a click led back to its \(reached.rawValue, privacy: .public)")
            }
        }
    }
}
