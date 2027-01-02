import AllInOneIMECore
import AllInOneIMEMac
import AppKit

@MainActor
final class AgentReturnKeeper {
    static let shared = AgentReturnKeeper()

    enum Outcome { case settled, soon, waiting, notKept }

    var longestWaitForMail: TimeInterval = 60
    var readers = AgentFieldReaders()
    var interval: TimeInterval = 2
    var boxes = AgentBoxesSeen<FieldIdentity>()
    var settled: @MainActor (_ id: String, _ notPutIn: String?) -> Void = { _, _ in }
    var asksIfTheLastWord: @MainActor (_ id: String) -> (@Sendable () -> Bool?)? = { _ in nil }
    var overtaken: @MainActor (_ id: String) -> Void = { _ in }
    private(set) var shown: [String: AgentTaskReturn] = [:] {
        didSet {
            if shown != oldValue { NotificationCenter.default.post(name: .allInOneIMEAgentReturnsChanged, object: self) }
        }
    }
    private var returns = AgentReturns()
    private var fields: [String: FieldIdentity] = [:]
    private var mails = AgentMailBoxes()
    private var asked: [String: Asked] = [:]
    private var repliesAsTold: [String: String] = [:]
    private var caretsToPlace: [PutIn] = []
    private var looking: Task<Void, Never>?
    private var lookingAgain: Task<Void, Never>?
    private var looksUntold = 0
    private var putting: (id: String, writing: Task<(AgentFieldReaders.Writing, hasFocus: Bool), Never>)?
    private var timer: Timer?
    private var keysTyped = 0
    private var lastReturn = -TimeInterval.infinity
    private var lastUseOfMail = -TimeInterval.infinity
    private var observers: [NSObjectProtocol] = []

    var isWatching: Bool { timer != nil }

    func keep(_ place: AgentPlace, typedBy controller: AllInOneIMEInputController?) -> (@Sendable (String) -> Void)? {
        keep(place, typedIn: controller.flatMap { DraftKeeper.shared.elementTypedIn(by: $0) })
    }

    func keep(_ place: AgentPlace, typedIn box: TypedIn?) -> (@Sendable (String) -> Void)? {
        guard let box, let field = box.identity, !(place.isMail && field.isOneLine) else { return nil }
        let pane = place.isMail ? mails.pane(of: field, in: place.app) : box.pane
        guard pane != .unknown else { return nil }
        let token = UUID().uuidString
        var (typed, unseen) = (place, place)
        (typed.pane, unseen.pane) = (pane, .unknown)
        returns.asked(token, at: place.isMail ? typed : unseen, now: readers.now())
        if !place.isMail { asked[token] = Asked(field: field, pane: pane) }
        let earlier = fields.filter { $0.value == field }.map(\.key)
        fields[token] = field
        boxes.wasTypedIn(field, at: typed)
        lastReturn = ProcessInfo.processInfo.systemUptime
        watch()
        Task { place.isMail ? await lookAtMail(field, in: place.app, asked: token, after: earlier) : await look() }
        return { id in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.began(id, asked: token, at: place, in: field) }
            }
        }
    }

    func began(_ id: String, asked token: String? = nil, at place: AgentPlace, in field: FieldIdentity) {
        returns.began(id, asked: token, at: place, now: readers.now())
        fields[id] = field
        if let token { asked[token]?.id = id }
        if token.flatMap({ asked[$0] })?.isElsewhere != true, !returns.isOnlyTold(id) { shown[id] = AgentTaskReturn(to: place) }
        log.notice("task \(id, privacy: .public): its result goes back to the box it was asked in (box seen empty: \(self.returns.wasEmptyWhenLeft(id), privacy: .public))")
        watch()
        Task { await look() }
    }

    private func lookAtMail(_ field: FieldIdentity, in app: String, asked token: String, after earlier: [String]) async {
        let start = lastReturn
        let text = await readers.settledText(of: field, in: app) { self.lastUseOfMail <= start + Self.slowestKey }
        if let text {
            if let before = mails.wasAsked(in: field, with: text), before != text { onlyTell(earlier) }
        } else {
            log.notice("a task was asked in a mail that changed at once, or in a field that isn't a mail's body: its result is only told")
            onlyTell([token])
        }
        await look()
    }

    private func onlyTell(_ tasks: [String]) {
        for id in tasks.flatMap({ returns.onlyTell($0) }) { shown[id] = nil }
    }

    private func giveUpMail(_ id: String, after wait: TimeInterval) {
        Task {
            try? await Task.sleep(for: .seconds(wait))
            await inTurn {
                self.returns.giveUp(id)
                self.forgetOthers()
            }
        }
    }

    private func held(in app: String) -> [FieldIdentity] {
        let ids = returns.ids(in: app)
        return fields.filter { ids.contains($0.key) }.map(\.value)
    }

    private func giveUpMails(in app: String, seen: [Seen]) {
        for seen in seen { returns.giveUpIfChanged(seen.told) }
        let gone = mails.gone(from: app, seen: seen.map(\.field))
        for (id, field) in fields where gone.contains(field) { returns.giveUp(id) }
        if returns.isWaiting(in: app), held(in: app).contains(where: { field in mails.holds(field) && !seen.contains { $0.field == field } }) {
            lookAgainSoon()
        }
    }

    private struct Asked {
        let field: FieldIdentity
        let pane: AgentPane
        var id: String?
        var isElsewhere = false
    }

    private func checkWhereAsked(_ seen: Seen) {
        for (token, task) in asked where task.field == seen.field && !task.isElsewhere && seen.told.pane != .unknown {
            guard seen.told.pane != task.pane else {
                returns.found(token, in: task.pane)
                asked[token] = nil
                continue
            }
            asked[token]?.isElsewhere = true
            if let id = task.id { shown[id] = nil }
            log.notice("a task was asked after its box went to another chat: its result is only told")
        }
    }

    func recall(putIn ids: [String]) {
        shown.merge(ids.map { ($0, AgentTaskReturn.putIn) }) { current, _ in current }
    }

    func holds(_ id: String) -> Bool { returns.ids.contains(id) }

    func letGo(_ id: String) {
        returns.letGo(id)
        if putting?.id == id { putting?.writing.cancel() }
        (fields[id], repliesAsTold[id], shown[id]) = (nil, nil, nil)
    }

    func ended(_ id: String, reply: String?, succeeded: Bool) async -> Outcome {
        guard returns.ended(id, reply: reply.map { AgentSpots.shared.restore($0, of: id) }, succeeded: succeeded) else {
            forgetOthers()
            return .notKept
        }
        repliesAsTold[id] = repliesAsTold[id] ?? reply
        await look()
        for _ in 0..<Self.looksAtOnce {
            guard let lookingAgain else { break }
            await lookingAgain.value
        }
        guard returns.ids.contains(id), !returns.isPut(id) else { return .settled }
        shown[id] = shown[id]?.waiting
        log.notice("task \(id, privacy: .public): its result waits for its box (box empty when left: \(self.returns.wasEmptyWhenLeft(id), privacy: .public))")
        guard shown[id]?.isMail == true else { return .waiting }
        giveUpMail(id, after: longestWaitForMail)
        return .soon
    }

    private static let looksAtOnce = 3

    func typed(_ key: UInt16?) {
        let isReturn = key.map(Self.returnKeys.contains) == true && !readers.insertsOnReturn()
        lastReturn = isReturn ? ProcessInfo.processInfo.systemUptime : -.infinity
        usedMail()
        guard !returns.isEmpty, let app = readers.frontmost() else { return }
        guard !isReturn else { return used(app) }
        keysTyped += 1
        returns.typed(in: app)
    }

    private func usedMail() {
        if AgentPlace.isMail(readers.frontmost()) { lastUseOfMail = ProcessInfo.processInfo.systemUptime }
    }

    func clicked() {
        usedMail()
        guard !returns.isEmpty, let app = readers.frontmost() else { return }
        used(app)
    }

    private func used(_ app: String) {
        returns.used(app)
        if returns.isWaiting(in: app) { lookAgainSoon() }
    }

    private static let returnKeys: Set<UInt16> = [36, 76]

    private var justUsed: Bool { readers.usedWithin(Self.quiet) }

    private var justTyped: Bool {
        let sinceReturn = ProcessInfo.processInfo.systemUptime - lastReturn
        return readers.usedWithin(min(Self.quiet, sinceReturn - Self.slowestKey))
    }

    private static let slowestKey: TimeInterval = 0.1

    func look() async { await inTurn { await self.lookOnce() } }

    func left(_ app: String) async {
        await inTurn {
            for (count, pause) in Self.looksOnLeaving.enumerated() {
                if count > 0 { try? await Task.sleep(for: pause) }
                guard count == 0 || self.readers.frontmost() != app else { return }
                for seen in await self.read(self.held(in: app), in: app, inFront: false) { self.returns.left(seen.told) }
            }
        }
    }

    private static let looksOnLeaving: [Duration] = [.zero, .milliseconds(300), .milliseconds(700)]

    private func inTurn(_ work: @escaping @MainActor () async -> Void) async {
        while let looking { await looking.value }
        let task = Task {
            await work()
            self.looking = nil
        }
        looking = task
        await task.value
    }

    private func lookOnce() async {
        returns.expire(now: readers.now())
        boxes.startLook()
        for app in returns.apps where !readers.secureInput() {
            let inFront = readers.frontmost() == app
            let (composing, afterKey, before) = (inFront && readers.composing(), inFront && justTyped, keysTyped)
            let all = await read(held(in: app), in: app, inFront: inFront)
            for var seen in all {
                seen.told.composing = composing || inFront && keysTyped != before
                seen.told.justTyped = afterKey
                seen.told.justOpened = boxes.hasJustOpened(seen.field, as: seen.told, at: ProcessInfo.processInfo.systemUptime)
                checkWhereAsked(seen)
                await placeCaretLeftBehind(in: seen)
                await settle(seen)
            }
            giveUpMails(in: app, seen: all)
        }
        forgetOthers()
    }

    private func read(_ held: [FieldIdentity], in app: String, inFront: Bool) async -> [Seen] {
        let readers = readers.with(mails)
        return await Task.detached(priority: .userInitiated) { () -> [Seen] in
            let focused = inFront ? readers.focused(app) : nil
            return Self.distinct([focused].compactMap { $0 } + held).compactMap { field in
                readers.read(field, app, inFront).map { Seen(field: field, told: $0) }
            }
        }.value
    }

    private struct Seen: Sendable {
        let field: FieldIdentity
        var told: AgentField
    }

    private struct PutIn {
        let field: FieldIdentity
        let text: String
        let inFrontSince: TimeInterval?
    }

    private struct InFront {
        private(set) var since: TimeInterval?
        private(set) var wasPressed = false

        mutating func look(_ isInFront: Bool, _ readers: AgentFieldReaders) {
            if isInFront, let since { wasPressed = wasPressed || readers.wasPressed(since: since) }
            since = isInFront ? since ?? ProcessInfo.processInfo.systemUptime : nil
        }
    }

    private func placeCaretLeftBehind(in seen: Seen) async {
        guard seen.told.inFront, let index = caretsToPlace.firstIndex(where: { $0.field == seen.field }) else { return }
        let left = caretsToPlace.remove(at: index)
        guard seen.told.holds(left.text) else { return }
        await follow(left.text, in: seen, since: left.inFrontSince ?? ProcessInfo.processInfo.systemUptime)
    }

    private func moveCaretIfFocused(in box: Seen, to end: Int, unlessPressedSince start: TimeInterval) async {
        let readers = readers.with(mails)
        await Task.detached(priority: .userInitiated) {
            let offset = readers.end(box.field, end)
            guard readers.hasFocus(box.field, in: box.told.app), !readers.wasPressed(since: start) else { return }
            readers.moveCaret(box.field, offset)
        }.value
    }

    private func settle(_ seen: Seen) async {
        var told = seen.told
        let inFront = readers.frontmost() == told.app
        guard inFront == told.inFront else {
            if told.inFront { returns.sawInFront(told) }
            return
        }
        told.composing = told.composing || inFront && readers.composing()
        told.justUsed = inFront && justUsed
        guard let draft = returns.draft(for: told) else {
            let mayChange = told.justTyped || told.justOpened || told.justUsed && returns.isWaiting(in: told.app)
            if mayChange, told.text.map(AgentField.isEmpty) == true { lookAgainSoon() }
            return
        }
        let start = ProcessInfo.processInfo.systemUptime
        guard !readers.secureInput() else { return lookAgainSoon() }
        let (writing, hasFocus) = await write(draft, in: seen, at: start)
        looksUntold = writing == .untold ? looksUntold + 1 : 0
        switch writing {
        case .notNow: return lookAgainSoon()
        case .untold:
            if looksUntold < Self.mostLooksUntold { lookAgainSoon() }
            return
        case .overtaken where holds(draft.id):
            letGo(draft.id)
            return overtaken(draft.id)
        case .overtaken: return
        case .taken, .refused: break
        }
        let wrote = writing == .taken
        returns.put(draft, wrote: wrote, seen: false)
        if wrote {
            if hasFocus, readers.frontmost() == told.app { readers.filled() }
            await follow(draft.text, in: seen, since: start)
        }
        log.notice("task \(draft.id, privacy: .public): its result \(wrote ? "put in its box" : "not taken by its box", privacy: .public) (\(draft.text.count, privacy: .public) chars, \(told.inFront ? "in front" : "behind", privacy: .public), \(self.returns.isPut(draft.id) ? "seen there" : "not seen there", privacy: .public))")
    }

    private func write(_ draft: AgentReturns.Draft, in seen: Seen, at start: TimeInterval) async -> (AgentFieldReaders.Writing, hasFocus: Bool) {
        let (access, isTheLastWord) = (readers.with(mails), asksIfTheLastWord(draft.id))
        let writing = Task.detached(priority: .userInitiated) {
            (access.writeIfFree(draft.text, seen.field, asSeen: seen.told, at: start, asking: isTheLastWord),
             hasFocus: access.hasFocus(seen.field, in: seen.told.app))
        }
        putting = (draft.id, writing)
        defer { putting = nil }
        return await writing.value
    }

    static let quiet: TimeInterval = 0.5
    private static let mostLooksUntold = 10

    private func lookAgainSoon() {
        guard lookingAgain == nil else { return }
        lookingAgain = Task {
            try? await Task.sleep(for: .seconds(Self.quiet))
            self.lookingAgain = nil
            await self.look()
        }
    }

    private static let looksAfterwards: [Duration] = [.milliseconds(50), .milliseconds(100), .milliseconds(200), .milliseconds(400), .milliseconds(400)]

    private func follow(_ text: String, in box: Seen, since start: TimeInterval) async {
        let readers = readers.with(mails)
        var inFront = InFront(since: box.told.inFront ? start : nil)
        for pause in Self.looksAfterwards {
            try? await Task.sleep(for: pause)
            let told = await Task.detached(priority: .userInitiated) { readers.read(box.field, box.told.app, box.told.inFront) }.value
            inFront.look(readers.frontmost() == box.told.app, readers)
            guard let told else { continue }
            let mayBeTheUsers = box.told.inFront || inFront.since != nil
            returns.saw(told, untouchedSincePut: !mayBeTheUsers || !readers.wasUsed(since: start))
            switch told.caretMove(sincePutIn: box.told) {
            case .stays: return
            case .notYet: continue
            case .to where inFront.wasPressed: return
            case let .to(end): await moveCaretIfFocused(in: box, to: end, unlessPressedSince: inFront.since ?? ProcessInfo.processInfo.systemUptime)
            }
        }
        guard !inFront.wasPressed else { return }
        caretsToPlace.append(PutIn(field: box.field, text: text, inFrontSince: inFront.since))
        log.notice("a task's result: its caret is looked at again when its box is in front")
    }

    private nonisolated static func distinct(_ fields: [FieldIdentity]) -> [FieldIdentity] {
        fields.reduce(into: []) { kept, field in
            if !kept.contains(field) { kept.append(field) }
        }
    }

    private func forgetOthers() {
        let givenUp = Set(returns.takeGivenUp().map(\.id))
        for (id, field) in fields where !returns.ids.contains(id) || returns.isPut(id) {
            shown[id] = repliesAsTold[id] == nil || givenUp.contains(id) ? nil : shown[id]?.putIn
            if let reply = repliesAsTold[id] { settled(id, givenUp.contains(id) ? reply : nil) }
            if mails.holds(field) { returns.letGo(id) }
        }
        fields = fields.filter { returns.ids.contains($0.key) }
        mails.keep(only: Array(fields.values))
        asked = asked.filter { returns.ids.contains($0.value.id ?? $0.key) }
        repliesAsTold = repliesAsTold.filter { returns.ids.contains($0.key) }
        caretsToPlace.removeAll { !fields.values.contains($0.field) }
        guard returns.isEmpty else { return }
        timer?.invalidate()
        timer = nil
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
    }

    private func watch() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.forgetExpired()
                self?.lookIfInFront()
            }
        }
        let center = NSWorkspace.shared.notificationCenter
        observers = [center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lookIfInFront() }
        }, center.addObserver(forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.lookAtWhatWasLeft(in: app) }
        }]
    }

    private func forgetExpired() {
        returns.expire(now: readers.now())
        forgetOthers()
    }

    private func lookAtWhatWasLeft(in app: String?) {
        guard let app = app?.lowercased(), let kept = returns.apps.first(where: { $0.lowercased() == app }) else { return }
        Task { await left(kept) }
    }

    private func lookIfInFront() {
        let front = readers.frontmost()
        guard looking == nil, returns.apps.contains(where: { $0 == front || AgentPlace.isMail($0) && returns.isWaiting(in: $0) }) else { return }
        Task { await look() }
    }
}
