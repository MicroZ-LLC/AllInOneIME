import AllInOneIMEMac
import AllInOneIMETestSupport
import AppKit
import Metal
import QuartzCore
import Testing

@MainActor
@Suite(.serialized)
struct SettingsRing080AcceptanceTests {
    @Test func theseTestsSeeWhatCoreAnimationDraws() throws {
        let side = CGFloat(40), shape = CALayer(), wheel = CAGradientLayer(), group = CALayer()
        group.frame = CGRect(x: 0, y: 0, width: side, height: side)
        wheel.type = .conic
        (wheel.startPoint, wheel.endPoint) = (CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.5, y: 0))
        wheel.colors = [NSColor.red, .red, .blue, .blue, .red].map(\.cgColor)
        wheel.frame = group.bounds
        shape.frame = group.bounds.insetBy(dx: 5, dy: 5)
        shape.cornerRadius = 15
        shape.backgroundColor = CGColor(gray: 0, alpha: 1)
        let holder = CALayer()
        holder.frame = group.bounds
        holder.addSublayer(shape)
        group.mask = holder
        group.addSublayer(wheel)
        let canvas = try RingCanvas(layer: group, size: group.bounds.size, ground: Shade(1, 1, 1))
        let picture = try canvas.draw()
        let left = picture.color(at: CGPoint(x: 10, y: 20)), right = picture.color(at: CGPoint(x: 30, y: 20))
        #expect(left.away(from: right) > 0.6, "a conic gradient isn't drawn here: \(left), \(right)")
        #expect(picture.color(at: CGPoint(x: 2, y: 2)).away(from: Shade(1, 1, 1)) < 0.03, "a mask isn't applied here")
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0.0
        spin.toValue = 2 * Double.pi
        spin.duration = 4
        spin.repeatCount = .infinity
        wheel.add(spin, forKey: "spin")
        let turned = try canvas.draw(after: 2).color(at: CGPoint(x: 10, y: 20))
        #expect(turned.away(from: left) > 0.6, "an animation doesn't move here: \(left), \(turned)")
        #expect(wheel.presentation() != nil, "a layer has no presentation here")
    }

    @Test(arguments: [true, false]) func theRingIsLitAllTheWayRoundTheGear(dark: Bool) throws {
        let scene = try RingScene(dark: dark, moves: true)
        for later in [0.0, 5, 11] {
            let around = try scene.draw(after: later).ring()
            let lights = around.map { $0.away(from: scene.ground) }
            #expect((lights.min() ?? 0) >= 0.06, "after \(later) s, at \(lights.firstIndex(of: lights.min() ?? 0) ?? -1) of \(lights.count): a gap")
        }
    }

    @Test(arguments: [true, false]) func blueOrangeAndVioletFlowRoundItAndWhiteOnADarkPanel(dark: Bool) throws {
        let around = try RingScene(dark: dark, moves: false).draw().ring()
        #expect(around.contains { $0.blue - $0.red >= 0.2 }, "no blue: \(around)")
        #expect(around.contains { $0.red - $0.blue >= 0.2 }, "no orange: \(around)")
        #expect(around.contains { $0.red - $0.green >= 0.04 && $0.blue - $0.green >= 0.06 }, "no violet: \(around)")
        if dark { #expect(around.contains { $0.darkest >= 0.4 && $0.brightest - $0.darkest <= 0.25 }, "no near-white: \(around)") }
    }

    @Test(arguments: [true, false]) func itsColorsJoinWithoutABreak(dark: Bool) throws {
        let around = try RingScene(dark: dark, moves: false).draw().ring()
        for (index, color) in around.enumerated() {
            let next = around[(index + 1) % around.count]
            #expect(color.away(from: next) <= 0.25, "at \(index) of \(around.count): \(color), then \(next)")
        }
    }

    @Test(arguments: [true, false]) func thePanelShowsThroughBetweenTheGearAndTheRingAndOutsideIt(dark: Bool) throws {
        let ground = Shade(0.45, 0.45, 0.45), scene = try RingScene(dark: dark, moves: false, ground: ground)
        let picture = try scene.draw()
        for angle in RingPixels.angles {
            for radius in [8.0, 18] {
                let color = picture.color(radius, angle)
                #expect(color.darkest >= 0.45 - 0.1 && color.brightest <= 0.45 + 0.2, "a ground \(radius) pt out at \(angle): \(color)")
            }
        }
    }

    @Test func theGearIsSilverOnADarkPanel() throws {
        let picture = try RingScene(dark: true, moves: false).draw()
        let inside = RingPixels.angles.flatMap { angle in stride(from: 1.0, through: 6, by: 0.5).map { picture.color($0, angle) } }
        let silver = inside.filter { $0.darkest >= 0.45 && $0.brightest - $0.darkest <= 0.1 }.count
        #expect(silver * 4 >= inside.count, "\(silver) of \(inside.count) points inside the ring are silver")
    }

    @Test(arguments: ["Settings", "设置"], [true, false]) func openingShowsTheWordOnTheLeftAndLeavesGearAndRingInPlace(word: String, dark: Bool) throws {
        let ground = dark ? Shade(0.1, 0.1, 0.12) : Shade(0.88, 0.88, 0.9)
        let scene = try RingScene(word: word, dark: dark, moves: false, ground: ground)
        let closed = try scene.draw()
        scene.view.open(true)
        #expect(scene.view.isOpen)
        let open = try scene.draw()
        let left = CGRect(x: 0, y: 0, width: scene.middle.x - 18, height: scene.size.height)
        let before = closed.colors(in: left), after = open.colors(in: left)
        #expect(left.width > 20 && before.allSatisfy { $0.away(from: scene.ground) < 0.03 }, "\(word) is there before it opens")
        let inked = after.filter { $0.away(from: scene.ground) >= 0.4 }.count, touched = after.filter { $0.away(from: scene.ground) >= 0.02 }.count
        #expect(inked >= 100, "\(word) isn't drawn: \(inked) points of ink")
        #expect(touched >= 3 * inked && touched < after.count, "\(word) has no pill of its own around it: \(touched) of \(after.count)")
        let ends = [closed, open].map { $0.rightEnd(from: scene.ground) }
        #expect(abs(ends[0] - ends[1]) <= 1, "the right edge moved from \(ends[0]) to \(ends[1])")
        if dark { #expect(open.ring().allSatisfy { $0.away(from: scene.ground) >= 0.1 }, "the ring is broken or elsewhere once open") }
        scene.view.open(false)
        let again = try scene.draw().colors(in: left)
        #expect(again.allSatisfy { $0.away(from: scene.ground) < 0.03 }, "\(word) stays after it closes")
    }

    @Test func theRightEdgeIsTheSameForEveryWord() {
        let button = CGRect(x: 420, y: 90, width: 24, height: 24)
        let frames = ["Settings", "设置", "Configuración"].map { SettingsRingView.frame(for: $0, button: button) }
        for frame in frames {
            #expect(frame.contains(button) && frame.midY == button.midY && frame.maxX == frames[0].maxX, "\(frames)")
            #expect(button.minX - frame.minX > frame.maxX - button.maxX, "no room for the word on the left: \(frame)")
        }
    }

    @Test(arguments: [true, false]) func theLightFlowsAndFlowsFasterAndBrighterWhilePointedAt(dark: Bool) throws {
        let scene = try RingScene(dark: dark, moves: true)
        #expect(scene.view.isMoving)
        let calm = try [1.0, 1.5].map { try scene.draw(after: $0).ring() }
        let moved = Shade.difference(calm[0], calm[1])
        #expect(moved > 0.01, "the light stands still: \(moved)")
        scene.view.open(true)
        #expect(scene.view.isMoving)
        let open = try [1.0, 1.5].map { try scene.draw(after: $0).ring() }
        #expect(Shade.difference(open[0], open[1]) > 1.3 * moved, "no faster: \(Shade.difference(open[0], open[1])) after \(moved)")
        let lights = [calm[0], open[0]].map { $0.map { $0.away(from: scene.ground) }.reduce(0, +) }
        #expect(lights[1] > lights[0] * 1.02, "no brighter: \(lights)")
        scene.view.still()
    }

    @Test func aPressFlashesOnce() throws {
        let scene = try RingScene(dark: true, moves: true)
        scene.view.press()
        let flash = try scene.draw(after: 0.1).ring(), later = try scene.draw(after: 1.5).ring()
        let lights = [flash, later].map { $0.map(\.darkest).reduce(0, +) / Double(RingPixels.angles.count) }
        #expect(lights[0] > lights[1] + 0.15, "no flash, or one that stays: \(lights)")
        scene.view.still()
    }

    @Test func withReducedMotionNothingMoves() throws {
        let scene = try RingScene(dark: true, moves: false)
        #expect(!scene.view.isMoving)
        let calm = try [0.0, 3].map { try scene.draw(after: $0).ring() }
        #expect(Shade.difference(calm[0], calm[1]) < 0.005)
        scene.view.open(true)
        scene.view.press()
        #expect(scene.view.isOpen && !scene.view.isMoving)
        let open = try [0.0, 0.1, 3].map { try scene.draw(after: $0) }
        for picture in open.dropFirst() {
            #expect(Shade.difference(open[0].everywhere, picture.everywhere) < 0.002, "something still moves")
        }
        scene.view.open(false)
        #expect(!scene.view.isOpen && !scene.view.isMoving)
    }

    @Test func theLightStopsByItselfAndFlowsAgainWhilePointedAt() async throws {
        let scene = try RingScene(dark: true, moves: true)
        #expect(scene.view.isMoving)
        try await Task.sleep(for: .seconds(1))
        #expect(scene.view.isMoving, "it stops within a second")
        let rests = try await scene.stops(within: 12)
        #expect(rests, "it still flows 13 s after it was shown")
        let stopped = try [0.0, 3].map { try scene.draw(after: $0).ring() }
        #expect(Shade.difference(stopped[0], stopped[1]) < 0.005, "it says it stopped and still moves")
        scene.view.open(true)
        #expect(scene.view.isMoving, "pointing at it doesn't start it again")
        scene.view.open(false)
        let restsAgain = try await scene.stops(within: 12)
        #expect(restsAgain, "it still flows 12 s after the pointer left")
    }

    @Test func theLightStopsWhereItIsWithoutAJump() throws {
        let scene = try RingScene(dark: true, moves: true)
        _ = try scene.draw()
        Thread.sleep(forTimeInterval: 1.5)
        let flowing = try scene.draw().ring()
        scene.view.still()
        let stopped = try scene.draw().ring()
        #expect(!scene.view.isMoving)
        #expect(Shade.difference(flowing, stopped) < 0.04, "it jumps when it stops")
    }
}

@Suite(.serialized, .removesItsScratch)
struct SettingsRing080PanelAcceptanceTests {
    @Test func thePanelsGearHasTheRingWhileThePanelIsUp() throws { try SettingsRingChild.run("shown") }

    @Test func pointingAtTheGearOpensItAndTheWholePillOpensSettings() throws { try SettingsRingChild.run("pointed") }

    @Test func nothingFlowsOnceThePanelIsHidden() throws { try SettingsRingChild.run("hidden") }

    @Test func thePanelReopensWithTheWordAway() throws { try SettingsRingChild.run("reopened") }
}

private struct Shade: CustomStringConvertible {
    var red, green, blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }

    var brightest: Double { max(red, green, blue) }
    var darkest: Double { min(red, green, blue) }
    var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
    var description: String { [red, green, blue].map { String(format: "%.2f", $0) }.joined(separator: " ") }

    func away(from other: Shade) -> Double { max(abs(red - other.red), abs(green - other.green), abs(blue - other.blue)) }

    static func difference(_ some: [Shade], _ others: [Shade]) -> Double {
        zip(some, others).map { $0.away(from: $1) }.reduce(0, +) / Double(max(some.count, 1))
    }
}

private struct RingPixels {
    static let angles = stride(from: 0.0, to: 360, by: 3).map { $0 }
    static let scale = 4

    let width: Int
    let height: Int
    let bytes: [UInt8]
    let middle: CGPoint
    let ground: Shade

    var everywhere: [Shade] { colors(in: CGRect(x: 0, y: 0, width: width / Self.scale, height: height / Self.scale)) }

    func pixel(_ column: Int, _ row: Int) -> Shade {
        let at = (min(max(row, 0), height - 1) * width + min(max(column, 0), width - 1)) * 4
        return Shade(Double(bytes[at + 2]) / 255, Double(bytes[at + 1]) / 255, Double(bytes[at]) / 255)
    }

    func color(at point: CGPoint) -> Shade { pixel(Int(point.x * CGFloat(Self.scale)), Int(point.y * CGFloat(Self.scale))) }

    func color(_ radius: Double, _ angle: Double) -> Shade {
        color(at: CGPoint(x: middle.x + radius * cos(angle * .pi / 180), y: middle.y + radius * sin(angle * .pi / 180)))
    }

    func ring() -> [Shade] {
        Self.angles.map { angle in
            let across = stride(from: 8.5, through: 14.5, by: 0.125).map { color($0, angle) }
            return across.max { $0.away(from: ground) < $1.away(from: ground) } ?? ground
        }
    }

    func colors(in area: CGRect) -> [Shade] {
        let scale = CGFloat(Self.scale)
        return (Int(area.minY * scale)..<Int(area.maxY * scale)).flatMap { row in
            (Int(area.minX * scale)..<Int(area.maxX * scale)).map { pixel($0, row) }
        }
    }

    func rightEnd(from ground: Shade) -> Double {
        let lit = (0..<width).last { column in (0..<height).contains { pixel(column, $0).away(from: ground) >= 0.15 } }
        return Double(lit ?? 0) / Double(Self.scale)
    }
}

@MainActor
private final class RingCanvas {
    private let root = CALayer(), content = CALayer()
    private let renderer: CARenderer
    private let texture: any MTLTexture
    private let queue: any MTLCommandQueue
    private let ground: Shade
    var middle: CGPoint

    init(layer: CALayer, size: CGSize, ground: Shade) throws {
        self.ground = ground
        middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let scale = CGFloat(RingPixels.scale), device = try #require(MTLCreateSystemDefaultDevice())
        let form = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(ceil(size.width) * scale),
                                                            height: Int(ceil(size.height) * scale), mipmapped: false)
        form.usage = [.renderTarget, .shaderRead]
        form.storageMode = .shared
        texture = try #require(device.makeTexture(descriptor: form))
        queue = try #require(device.makeCommandQueue())
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        renderer = CARenderer(mtlTexture: texture, options: [kCARendererColorSpace: space, kCARendererMetalCommandQueue: queue])
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.frame = CGRect(x: 0, y: 0, width: texture.width, height: texture.height)
        root.backgroundColor = ground.cgColor
        content.anchorPoint = .zero
        content.bounds = CGRect(origin: .zero, size: size)
        content.position = .zero
        content.transform = CATransform3DMakeScale(scale, scale, 1)
        layer.frame = content.bounds
        content.addSublayer(layer)
        root.addSublayer(content)
        renderer.layer = root
        renderer.bounds = root.bounds
        CATransaction.commit()
    }

    func draw(after later: Double = 0) throws -> RingPixels {
        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime() + later, timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        let done = try #require(queue.makeCommandBuffer())
        done.commit()
        done.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: texture.width * texture.height * 4)
        texture.getBytes(&bytes, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        return RingPixels(width: texture.width, height: texture.height, bytes: bytes, middle: middle, ground: ground)
    }
}

@MainActor
private final class RingScene {
    let view: SettingsRingView
    let size: CGSize
    let middle: CGPoint
    let ground: Shade
    private let canvas: RingCanvas

    init(word: String = "Settings", dark: Bool, moves: Bool, ground: Shade? = nil) throws {
        let button = CGRect(x: 300, y: 200, width: 24, height: 24), frame = SettingsRingView.frame(for: word, button: button)
        self.ground = ground ?? (dark ? Shade(0.1, 0.1, 0.12) : Shade(0.96, 0.96, 0.97))
        size = frame.size
        middle = CGPoint(x: button.midX - frame.minX, y: button.midY - frame.minY)
        view = SettingsRingView(frame: CGRect(origin: .zero, size: frame.size))
        canvas = try RingCanvas(layer: try #require(view.layer), size: frame.size, ground: self.ground)
        canvas.middle = middle
        view.show(word, dark: dark, moves: moves)
    }

    func draw(after later: Double = 0) throws -> RingPixels { try canvas.draw(after: later) }

    func stops(within seconds: Double) async throws -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while view.isMoving, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        return !view.isMoving
    }
}

private enum SettingsRingChild {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let compiled: Result<URL, Error> = Result { try compile() }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func run(_ scenario: String) throws {
        let log = TestScratch.temporary("settings-ring-\(UUID().uuidString).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log), process = Process()
        defer { try? handle.close() }
        process.executableURL = try compiled.get()
        process.arguments = [scenario]
        process.currentDirectoryURL = repository
        (process.standardOutput, process.standardError) = (handle, handle)
        try process.run()
        let deadline = Date().addingTimeInterval(60)
        while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
            throw Failure(description: "the settings ring child timed out")
        }
        let output = try String(contentsOf: log, encoding: .utf8)
        #expect(process.terminationStatus == 0 && output.contains("SETTINGS RING PASS \(scenario)"), "\(output.suffix(4000))")
    }

    static func compile() throws -> URL {
        let scratch = TestScratch.temporary("settings-ring-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let main = scratch.appendingPathComponent("Main.swift"), executable = scratch.appendingPathComponent("settings-ring")
        try program.write(to: main, atomically: true, encoding: .utf8)
        let sources = ["CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift",
                       "CandidatePanel+ChatSelection.swift", "CandidatePanel+ChatContinue.swift", "CommandIcons.swift",
                       "LiveSettings.swift"].map { repository.appendingPathComponent("Sources/AllInOneIME/" + $0).path }
        let result = try SourceCompiler.compile(repository: repository, sources: sources + [main.path], executable: executable,
                                                parseAsLibrary: true, timeout: 300)
        guard result.status == 0 else { throw Failure(description: result.output) }
        return executable
    }

    static let program = #"""
    import AllInOneIMECore
    import AllInOneIMEMac
    import AppKit

    @MainActor final class Calls {
        var settings = 0
        var others: [String] = []
    }

    @MainActor final class Scene {
        let view = CandidateView()
        let calls = Calls()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 400), styleMask: [.borderless], backing: .buffered, defer: true)
        var failures = 0

        init() {
            window.isReleasedWhenClosed = false
            view.minimumWidth = 520
            window.contentView = NSView()
            window.contentView?.addSubview(view)
            set("ab")
            let calls = self.calls
            view.pointer.take(by: view, .init(
                select: { calls.others.append("select \($0)") }, delete: { calls.others.append("delete \($0)") },
                scroll: { calls.others.append("scroll \($0)") }, chip: { _ in calls.others.append("chip") },
                handoff: { calls.others.append("handoff \($0)") }, caret: { calls.others.append("caret \($0)") },
                text: { _ in calls.others.append("text") }, settings: { calls.settings += 1 }))
        }

        var rings: [SettingsRingView] { view.subviews.compactMap { $0 as? SettingsRingView } }
        var gear: NSRect { view.settingsFrame ?? .zero }
        var onGear: NSPoint { NSPoint(x: gear.midX, y: gear.midY) }
        var onWord: NSPoint { NSPoint(x: gear.minX - 16, y: gear.midY) }
        var away: NSPoint { NSPoint(x: gear.minX - 200, y: gear.midY) }

        func expect(_ condition: Bool, _ message: String) {
            if !condition {
                failures += 1
                print("FAIL: " + message)
            }
        }

        func set(_ footer: String, gear: Bool = true) {
            var model = PanelModel(rows: [PanelModel.Row(label: "1", text: "a", kind: .candidate)], highlighted: 0, footer: footer)
            model.showsSettings = gear
            view.model = model
            view.frame = NSRect(origin: .zero, size: view.contentSize)
        }

        func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
        }

        func click(_ point: NSPoint) { if let event = event(.leftMouseDown, point) { view.mouseDown(with: event) } }
        func move(_ point: NSPoint) { if let event = event(.mouseMoved, point) { view.mouseMoved(with: event) } }

        func shown() {
            expect(rings.isEmpty, "a ring before the panel is up")
            view.motionShown(true)
            guard CandidateView.seesThrough else { return expect(rings.allSatisfy(\.isHidden), "a ring with Reduce Transparency or Increase Contrast") }
            guard rings.count == 1, let ring = rings.first else { return expect(false, "\(rings.count) rings") }
            expect(!ring.isHidden && !ring.isOpen && ring.frame.contains(gear), "the ring \(ring.frame) isn't round the gear \(gear)")
            expect(ring.isMoving == !CandidateView.reducesMotion, "moving: \(ring.isMoving), Reduce Motion: \(CandidateView.reducesMotion)")
            set("abc")
            view.motionShown(true)
            expect(rings.count == 1 && rings.first === ring, "typing replaces the ring")
            set("abc", gear: false)
            expect(rings.isEmpty, "the ring stays where there is no gear")
        }

        func pointed() {
            view.motionShown(true)
            guard CandidateView.seesThrough, let ring = rings.first else { return expect(!CandidateView.seesThrough, "no ring") }
            click(onWord)
            expect(calls.settings == 0, "a click left of the closed gear opens Settings")
            move(onWord)
            expect(!ring.isOpen, "pointing left of the closed gear opens it")
            let edge = ring.frame.maxX, place = gear
            move(onGear)
            expect(ring.isOpen, "pointing at the gear doesn't open it")
            for _ in 0..<5 {
                move(onWord)
                expect(ring.isOpen, "it closes with the pointer on the word")
            }
            click(onWord)
            expect(calls.settings == 1 && calls.others.isEmpty, "a click on the word: \(calls.settings) times Settings and \(calls.others)")
            click(onGear)
            expect(calls.settings == 2 && calls.others.isEmpty, "a click on the open gear: \(calls.settings) times Settings and \(calls.others)")
            expect(ring.frame.maxX == edge && gear == place, "opening moves the gear")
            move(away)
            expect(!ring.isOpen, "it stays open with the pointer away")
            click(onWord)
            expect(calls.settings == 2, "a click where the word was opens Settings")
        }

        func hidden() {
            view.motionShown(true)
            guard CandidateView.seesThrough, let ring = rings.first else { return expect(!CandidateView.seesThrough, "no ring") }
            move(onGear)
            view.motionShown(false)
            expect(rings.isEmpty || !ring.isMoving, "a ring is left in the hidden panel")
            expect(!ring.isMoving, "the light flows in a hidden panel")
            set("abcd")
            expect(rings.allSatisfy { !$0.isMoving }, "a change of the hidden panel starts the light")
        }

        func reopened() {
            view.motionShown(true)
            guard CandidateView.seesThrough, !rings.isEmpty else { return expect(!CandidateView.seesThrough, "no ring") }
            move(onGear)
            click(onGear)
            view.panelHidden()
            view.motionShown(false)
            set("ab")
            view.motionShown(true)
            expect(rings.count == 1 && rings.first?.isOpen == false, "the panel reopens with the word out and the pointer elsewhere")
        }
    }

    @main struct Main {
        @MainActor static func main() {
            _ = NSApplication.shared
            let scene = Scene(), scenario = CommandLine.arguments.dropFirst().first ?? ""
            switch scenario {
            case "shown": scene.shown()
            case "pointed": scene.pointed()
            case "hidden": scene.hidden()
            case "reopened": scene.reopened()
            default: scene.expect(false, "unknown scenario")
            }
            if scene.failures == 0 { print("SETTINGS RING PASS \(scenario)") } else { exit(1) }
        }
    }
    """#
}
