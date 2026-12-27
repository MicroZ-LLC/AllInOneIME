import AppKit
import Testing
@testable import AllInOneIMEMac

@MainActor
struct SettingsRingTests {
    private static let button = CGRect(x: 300, y: 200, width: 24, height: 24)

    @Test func theLightIsAThinRingThatFadesOutOnBothSides() {
        #expect(SettingsRing.line(SettingsRing.radius) == 1)
        #expect(SettingsRing.line(0) < 0.01 && SettingsRing.line(SettingsRing.radius + SettingsRing.room) < 0.01)
        #expect(SettingsRing.line(SettingsRing.radius + 2) < 0.2 && SettingsRing.line(SettingsRing.radius + 2) > 0.02)
    }

    @Test(arguments: [true, false]) func itsColorsMeetWithoutAJump(dark: Bool) {
        let colors = SettingsRing.colors(dark: dark)
        #expect(colors.first == colors.last)
        for (color, next) in zip(colors, colors.dropFirst()) {
            let step = max(abs(color.red - next.red), abs(color.green - next.green), abs(color.blue - next.blue))
            #expect(step <= 0.24, "from \(color) to \(next)")
        }
    }

    @Test func itsBrightnessNeverBreaksTheRing() throws {
        let swells = SettingsRing.swells(), first = try #require(swells.first), last = try #require(swells.last)
        #expect(abs(first - last) < 0.001 && swells.allSatisfy { (0.4...1).contains($0) })
    }

    @Test(arguments: [true, false]) func theWordReadsOnThePanel(dark: Bool) {
        let pill = SettingsRing.pill(dark: dark)
        for ground in PanelGround.layer(pill.color, pill.alpha, over: PanelGround.behindText(dark: dark, seesThrough: true)) {
            #expect(MagicKeyPalette.contrast(SettingsRing.ink(dark: dark), ground) >= PanelGround.textContrast)
        }
    }

    @Test func itOpensToTheLeftOfAButtonThatStaysInPlace() {
        let frame = SettingsRingView.frame(for: "Settings", button: Self.button)
        #expect(frame.maxX == Self.button.maxX + SettingsRing.room && frame.midY == Self.button.midY)
        #expect(SettingsRingView.openWidth("Settings") > SettingsRingView.openWidth("设置"))
        #expect(SettingsRingView.openWidth("设置") > 2 * SettingsRing.side)
    }

    @Test func itFlowsWhenShownAndStandsStillWhereMotionIsReduced() {
        let ring = SettingsRingView(frame: SettingsRingView.frame(for: "Settings", button: Self.button))
        ring.show("Settings", dark: true, moves: true)
        #expect(ring.isMoving)
        ring.show("Settings", dark: true, moves: false)
        #expect(!ring.isMoving)
        ring.open(true)
        #expect(ring.isOpen && !ring.isMoving)
    }

    @Test func reducingMotionStopsWhatIsStillMoving() {
        let place = SettingsRingView.frame(for: "Settings", button: Self.button)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: place.size), styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let ring = SettingsRingView(frame: CGRect(origin: .zero, size: place.size))
        window.contentView?.addSubview(ring)
        ring.show("Settings", dark: true, moves: true)
        ring.open(true)
        ring.press()
        let whole = SettingsRingView.openWidth("Settings") - SettingsRing.side
        #expect(ring.reach < whole && !Self.animations(in: ring.layer).isEmpty)
        ring.show("Settings", dark: true, moves: false)
        #expect(ring.reach == whole, "the footer still slides away")
        #expect(Self.animations(in: ring.layer) == [], "something still moves")
    }

    private static func animations(in layer: CALayer?) -> [String] {
        guard let layer else { return [] }
        return (layer.animationKeys() ?? []) + (layer.sublayers ?? []).flatMap { animations(in: $0) }
    }

    @Test func itFlowsForAsLongAsThePointerIsOnIt() {
        let ring = SettingsRingView(frame: SettingsRingView.frame(for: "Settings", button: Self.button))
        ring.show("Settings", dark: false, moves: true)
        ring.open(true)
        #expect(ring.isOpen && ring.isMoving)
        #expect(ring.reach == SettingsRingView.openWidth("Settings") - SettingsRing.side)
        ring.still()
        #expect(!ring.isMoving)
    }
}
