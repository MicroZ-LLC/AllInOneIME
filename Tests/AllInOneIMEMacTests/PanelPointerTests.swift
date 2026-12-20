import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

struct PanelPointerTests {
    enum Part { case source, target }

    final class World: @unchecked Sendable {
        private let lock = NSLock()
        private var time: TimeInterval = 1000
        private var used: [TimeInterval] = []

        var now: TimeInterval { lock.withLock { time } }
        func advance(_ seconds: TimeInterval) { lock.withLock { time += seconds } }
        func pointerUsed() { lock.withLock { used.append(time) } }
        func pointerUsed(within seconds: TimeInterval) -> Bool { lock.withLock { used.contains { time - $0 < seconds } } }
    }

    struct Model: AppleModelBackend {
        var availability: AppleModelAvailability { .available }
        var contextSize: Int { 4096 }
        var supportedLanguages: Set<String> { ["en", "zh"] }
        func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
            AsyncThrowingStream { continuation in
                continuation.yield(AppleModelSnapshot(text: "ld, how are you? Fine."))
                continuation.finish()
            }
        }
    }

    static func field(_ world: World) -> FakeHost {
        var config = Config.default
        config.provider = .apple
        config.uiLanguage = "en"
        config.setOrder([Language.english])
        config.setOrder([OutputLanguage.english, .chinese])
        config.autocomplete = true
        let settings = config
        var services = SessionServices(converter: Converter(loadConfig: { settings }, appleModel: Model()), loadSettings: { settings })
        let engine = FakeEngine()
        services.levelOne = { .engine(engine) }
        services.uptime = { world.now }
        services.pointerUsedWithin = { world.pointerUsed(within: $0) }
        let host = FakeHost(services: services)
        host.appTypesKeys = true
        host.focus()
        return host
    }

    static func session(_ field: FakeHost, rows: Bool) -> PanelPointer<Part>.Handlers {
        .session({ [weak field] in field?.send($0) }, rows: rows, chip: rows ? { _ in } : nil)
    }

    func wheelOverTheLine(then key: KeyEvent) -> (took: Bool, line: FakeHost, candidates: FakeHost, pointer: PanelPointer<Part>) {
        let world = World()
        let pointer = PanelPointer<Part>()
        let candidates = Self.field(world), line = Self.field(world)
        pointer.take(by: candidates, Self.session(candidates, rows: true))
        line.type("Hello wor")
        world.advance(0.2)
        line.fireTimers { if case .autocomplete = $0 { true } else { false } }
        #expect(line.settle(timeout: 15) { line.ghost != nil }, "a suggestion")
        pointer.take(by: line, Self.session(line, rows: false))
        world.advance(0.5)
        world.pointerUsed()
        pointer.scrolled(1)
        world.advance(0.1)
        return (line.press(key), line, candidates, pointer)
    }

    @Test func whoeverShowsSomethingTakesEveryHandler() {
        let (_, line, _, pointer) = wheelOverTheLine(then: FakeHost.tab)
        #expect(pointer.owner === line)
        #expect(pointer.handlers.select == nil && pointer.handlers.delete == nil && pointer.handlers.chip == nil,
                "no row to pick on the line, and nothing left to field 1")
        #expect(pointer.handlers.scroll != nil)
    }

    @Test func tabAfterTheWheelOverTheLinePutsTheSuggestionIn() {
        let (took, line, candidates, _) = wheelOverTheLine(then: FakeHost.tab)
        #expect(took, "Tab is the input method's, not the app's")
        #expect(line.document == "Hello world, how are you?" && line.ghost == nil, "\(line.document)")
        #expect(candidates.session.caretMayHaveMoved(within: 60), "field 1's session had none of the wheel")
    }

    @Test func escAfterTheWheelOverTheLineTakesItDown() {
        let (took, line, _, _) = wheelOverTheLine(then: FakeHost.escape)
        #expect(took, "Esc is the input method's, not the app's")
        #expect(line.document == "Hello wor" && line.ghost == nil, "\(line.document)")
    }

    @Test func aNoticeOfNoFieldTakesItWithNothing() {
        let world = World()
        let pointer = PanelPointer<Part>()
        let field = Self.field(world)
        pointer.take(by: field, Self.session(field, rows: true))
        let notice = NSObject()
        pointer.take(by: notice, .none)
        #expect(pointer.owner === notice)
        world.pointerUsed()
        pointer.scrolled(1)
        world.advance(0.1)
        #expect(field.session.caretMayHaveMoved(within: 60), "the field had none of it")
    }

    @Test func theInputMethodTakesThePanelOnlyWithTake() throws {
        let folder = StringCatalogTests.root.appendingPathComponent("Sources/AllInOneIME")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        #expect(files.count > 20)
        let set = try NSRegularExpression(pattern: #"\b(panel|CandidatePanel\.shared)(\.view)?\.(owner|onSelect|onDelete|onScroll|onChip)\s*=[^=]"#)
        var found: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for (number, line) in source.components(separatedBy: "\n").enumerated()
            where set.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
                found.append("\(file.lastPathComponent):\(number + 1): \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(found.isEmpty, "\(found.joined(separator: "\n"))")
    }
}
