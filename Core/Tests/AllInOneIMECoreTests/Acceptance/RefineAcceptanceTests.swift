import Foundation
import os
import Testing
@testable import AllInOneIMECore

// Shared offline provider and composer rig retained for question and selection tests. The old
// result-panel acceptance cases were replaced by AICommandsAcceptanceTests.

// MARK: - A provider that records every request

/// Serves queued replies per host and keeps every request body, in order.
final class RAStubProtocol: URLProtocol, @unchecked Sendable {
    enum Reply: Sendable {
        /// A streamed Claude API answer with this text.
        case answer(String)
        /// An HTTP error.
        case status(Int)
    }

    private struct State {
        var replies: [String: [Reply]] = [:]
        var bodies: [String: [Data]] = [:]
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static func enqueue(_ host: String, _ replies: Reply...) {
        state.withLock { $0.replies[host, default: []] += replies }
    }

    static func bodies(_ host: String) -> [Data] { state.withLock { $0.bodies[host] ?? [] } }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RAStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    private static func body(of request: URLRequest) -> Data {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data
    }

    static func sse(_ text: String) -> Data {
        let delta = try! JSONSerialization.data(withJSONObject: [
            "type": "content_block_delta", "index": 0, "delta": ["type": "text_delta", "text": text],
        ] as [String: Any])
        return Data([
            "event: message_start", #"data: {"type":"message_start","message":{"id":"msg_1"}}"#, "",
            "event: content_block_delta", "data: " + String(decoding: delta, as: UTF8.self), "",
            #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#, "",
            #"data: {"type":"message_stop"}"#, "", "",
        ].joined(separator: "\n").utf8)
    }

    override func startLoading() {
        let request = self.request
        let host = request.url?.host ?? ""
        let body = Self.body(of: request)
        let reply = Self.state.withLock { state -> Reply in
            state.bodies[host, default: []].append(body)
            guard var queue = state.replies[host], !queue.isEmpty else { return .status(599) }
            let next = queue.removeFirst()
            state.replies[host] = queue
            return next
        }
        guard let url = request.url else { return }
        switch reply {
        case let .answer(text):
            let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "text/event-stream"])!
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Self.sse(text))
        case let .status(code):
            let http = HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(#"{"type":"error","error":{"type":"api_error","message":"boom"}}"#.utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// A request as the Claude API got it.
struct RASent {
    var system: String
    /// (role, text), oldest first.
    var messages: [(role: String, text: String)]

    init(_ data: Data) throws {
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        system = json["system"] as? String ?? ""
        let raw = try #require(json["messages"] as? [[String: Any]])
        messages = raw.map { ($0["role"] as? String ?? "", $0["content"] as? String ?? "") }
    }

    var lastUser: String { messages.last { $0.role == "user" }?.text ?? "" }
    var assistantTexts: [String] { messages.filter { $0.role == "assistant" }.map(\.text) }
}

// MARK: - Keys

private let raAt = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
private let raTab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
private let raOptionSpace = KeyEvent(keyCode: VirtualKey.space, characters: "\u{A0}", charactersIgnoringModifiers: " ", modifiers: .option)

// MARK: - The input controller, stood in for

/// A composer with a fake pinyin engine, wired to a `Converter` whose provider is `RAStubProtocol` at `host`.
final class RARig {
    let engine = FakeEngine()
    let composer: Composer
    let host: String
    let converter: Converter
    /// Every effect the composer returned for keys, in order.
    var effects: [Composer.Effect] = []
    /// Secure input on: requests are refused as the input controller refuses them.
    var secureInput = false
    static let secureMessage = "Secure input is on (a password field or the lock screen): nothing was sent to the AI"

    init(host: String = "refine-\(UUID().uuidString.lowercased()).test", actionKey: ActionKey = .enter,
         outputLanguages: [OutputLanguage] = [.english],
         selection: Composer.Selection? = nil, commands: [Command] = Command.builtins) {
        self.host = host
        composer = Composer(engine: engine, actionKey: actionKey)
        composer.commands = commands
        if let selection { composer.readSelection = { selection } }
        var config = Config.default
        config.provider = .anthropic
        config.anthropic.baseURL = "https://\(host)"
        config.outputLanguages = outputLanguages
        let fixed = config
        converter = Converter(client: BedrockClient(session: RAStubProtocol.session()), loadConfig: { fixed },
                              loadKey: { provider, _ in provider == .anthropic ? "sk-test" : nil },
                              loadJargon: { _ in [] })
    }

    var c: Composer { composer }

    @discardableResult
    func key(_ event: KeyEvent) -> [Composer.Effect] {
        let out = composer.handleKeyDown(event).effects
        effects += out
        return out
    }

    /// Each character as a key (English letters as typed, pinyin through the fake engine in Chinese).
    @discardableResult
    func type(_ s: String) -> [Composer.Effect] {
        s.flatMap { ch -> [Composer.Effect] in
            let text = String(ch)
            let shifted = ch.isUppercase
            return key(KeyEvent(keyCode: 0, characters: text, modifiers: shifted ? .shift : []))
        }
    }

    /// "@", the palette letters, Tab: "@name ".
    func pick(_ letters: String) {
        key(raAt)
        type(letters)
        key(raTab)
    }

    func shiftTap(at t: Double) -> [Composer.Effect] {
        _ = composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: t)
        return composer.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: t + 0.1)
    }

    /// The requests the provider got, decoded.
    func sent() throws -> [RASent] { try RAStubProtocol.bodies(host).map(RASent.init) }

    /// Does what the input controller does with the start effects among `effects`, to the end of each stream.
    func perform(_ effects: [Composer.Effect]) async {
        for effect in effects {
            let stream: AsyncThrowingStream<ConversionUpdate, Error>
            let id: Int
            switch effect {
            case let .startConversion(input, rid):
                id = rid
                if secureInput { _ = composer.fail(Self.secureMessage, id: id); continue }
                let command = composer.activeCommand?.kind == .convert ? composer.activeCommand : nil
                let (mode, text) = WritingMode.parse(command, input)
                stream = converter.convert(text, mode: mode)
            case let .startCommand(command, input, rid):
                id = rid
                if secureInput { _ = composer.fail(Self.secureMessage, id: id); continue }
                stream = converter.generate(command, input: input)
            case let .startRefine(refinement, rid):
                id = rid
                if secureInput { _ = composer.fail(Self.secureMessage, id: id); continue }
                switch refinement.request {
                case let .writing(command, input):
                    let (mode, text) = WritingMode.parse(command?.kind == .convert ? command : nil, input)
                    stream = converter.convert(text, mode: mode, turns: refinement.turns)
                case let .command(command, input):
                    stream = converter.generate(command, input: input, turns: refinement.turns)
                }
            default:
                continue
            }
            do {
                for try await update in stream {
                    lastFromCache = update.fromCache
                    _ = composer.receive(update.result, isFinal: update.isFinal, id: id)
                }
            } catch {
                _ = composer.fail("failed: \(error)", id: id)
            }
        }
    }

    var lastFromCache = false

    /// A key, and what the input controller would do with its effects.
    @discardableResult
    func press(_ event: KeyEvent) async -> [Composer.Effect] {
        let out = key(event)
        await perform(out)
        return out
    }

    /// The rows shown (not the original, row 0).
    var rows: [String] { composer.choices.filter { $0.kind != .original }.map(\.text) }
}

struct EditRefineAcceptanceTests {
    @Test func selectionEditStillSendsShiftReturnRefineAndReplacesTheSelection() async throws {
        let selected = "this sentence have a error"
        let selection = Composer.Selection(text: selected, range: 0..<selected.utf16.count)
        let rig = RARig(selection: selection)
        RAStubProtocol.enqueue(rig.host, .answer("This sentence contains an error."),
                               .answer("This sentence has a mistake."))
        rig.c.setInputMode(.english)
        rig.pick("i")
        rig.type("more formal")
        let first = await rig.press(enterKey)
        let input = Prompt.editRequest(instruction: "improve: more formal", text: selected)
        #expect(first.contains(.startCommand(.edit, input: input, id: 1)))
        #expect(rig.rows == ["This sentence contains an error."], "\(rig.c.phase) \(rig.c.result)")
        rig.type("shorter")
        let refined = await rig.press(shiftEnterKey)
        #expect(refined.contains { if case .startRefine = $0 { return true }; return false })
        #expect(rig.rows == ["This sentence has a mistake."])
        let sent = try rig.sent()
        try #require(sent.count == 2)
        #expect(sent[1].messages.map(\.role) == ["user", "assistant", "user"])
        #expect(sent[1].messages[0].text == input)
        #expect(sent[1].messages[1].text == "This sentence contains an error.")
        #expect(sent[1].lastUser.contains("shorter"))
        let pick = rig.key(enterKey)
        #expect(pick.contains(.replaceSelection("This sentence has a mistake.", selection)))
    }
}
