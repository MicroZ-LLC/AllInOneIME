import AppKit
import Testing
@testable import AllInOneIMEMac

struct VoiceLineTests {
    private func line(_ look: VoiceLook, text: Double = 0, heard: Double? = nil, seconds: Double, from start: VoiceLine = VoiceLine()) -> VoiceLine {
        var line = start
        for frame in 0..<Int(seconds * 60) {
            line.advance(look, textWidth: text, heard: heard, age: Double(frame) / 60, by: 1.0 / 60, jumps: false)
        }
        return line
    }

    @Test func itRestsSmallAndStill() {
        let resting = line(VoiceLook(), seconds: 1)
        #expect(resting.width == VoiceLine.restingWidth && resting.caret == 0 && resting.isSettled)
    }

    @Test func itOpensBeforeTheFirstWordAndFollowsTheVoice() {
        let quiet = line(VoiceLook(stage: .hearing), seconds: 1), loud = line(VoiceLook(stage: .hearing), heard: 1, seconds: 1)
        #expect(quiet.width > VoiceLine.restingWidth * 1.5)
        #expect(loud.length > quiet.length && loud.strength > quiet.strength && loud.width == quiet.width)
        #expect(!loud.isSettled)
    }

    @Test func theCaretGlidesToTheEndOfTheWords() {
        let start = line(VoiceLook(stage: .hearing), text: 60, seconds: 1)
        let soon = line(VoiceLook(stage: .hearing), text: 120, seconds: 0.05, from: start)
        #expect(soon.caret > 60 && soon.caret < 120)
        #expect(line(VoiceLook(stage: .hearing), text: 120, seconds: 0.4, from: start).caret == 120)
    }

    @Test func longWordsKeepTheirEndInSight() {
        let long = line(VoiceLook(stage: .hearing), text: 900, heard: 1, seconds: 2)
        #expect(long.width == VoiceLine.widest && long.caretX == long.width - VoiceLine.hearingTail && long.textX < 0)
        #expect(line(VoiceLook(stage: .settling), text: 900, seconds: 1, from: long).caretX == VoiceLine.widest - VoiceLine.tail)
    }

    @Test func placedWordsShowThenFoldAway() {
        let heard = line(VoiceLook(stage: .settling), text: 150, seconds: 1)
        let shown = line(VoiceLook(stage: .placed), text: 150, seconds: 0.7, from: heard)
        #expect(shown.caret == 150 && !shown.isSettled)
        let folded = line(VoiceLook(stage: .placed), text: 150, seconds: 2.5, from: heard)
        #expect(folded.width == VoiceLine.restingWidth && folded.caret == 0 && folded.isSettled)
    }

    @Test(arguments: [VoiceLook.Stage.hearing, .settling, .placed, .kept]) func wordsThatFitAreShownWhole(stage: VoiceLook.Stage) {
        for text in [0.0, 20, 60, 165, 300] {
            let settled = line(VoiceLook(stage: stage), text: text, seconds: 0.75)
            #expect(settled.textX >= VoiceLine.inset, "\(text) pt")
        }
    }

    @Test func wordsThatFitStayInPlaceWhileItOpensAndCloses() {
        var line = VoiceLine()
        let steps = [(VoiceLook(stage: .hearing), 0.0), (VoiceLook(stage: .hearing), 60), (VoiceLook(stage: .hearing), 180), (VoiceLook(stage: .settling), 180)]
        for (look, text) in steps {
            for frame in 0..<40 {
                line.advance(look, textWidth: text, heard: 0.5, age: Double(frame) / 60, by: 1.0 / 60, jumps: false)
                #expect(abs(line.textX - VoiceLine.inset) < 0.001, "\(look.stage) \(text) pt, frame \(frame)")
            }
        }
    }

    @Test func withLessMotionItJumpsAndIgnoresTheVoice() {
        var quiet = VoiceLine(), loud = VoiceLine()
        quiet.advance(VoiceLook(stage: .hearing), textWidth: 80, heard: 0, age: 0, by: 0, jumps: true)
        loud.advance(VoiceLook(stage: .hearing), textWidth: 80, heard: 1, age: 0, by: 0, jumps: true)
        #expect(quiet == loud && quiet.caret == 80 && quiet.isSettled)
    }
}

@MainActor
struct VoiceLineViewTests {
    @Test func itAsksForTheWidthItNeedsAndLetsClicksThrough() {
        let view = VoiceLineView(frame: NSRect(x: 0, y: 0, width: 400, height: 40))
        var asked: [CGFloat] = []
        view.widthChanged = { asked.append($0) }
        view.look = VoiceLook(stage: .hearing, text: "我们周四下午三点开会")
        for _ in 0..<60 { view.advance(by: 1.0 / 60, moves: true) }
        #expect(asked.count > 3 && asked.last == view.wantedWidth && view.wantedWidth > 200)
        #expect(view.hitTest(NSPoint(x: 200, y: 20)) == nil)
    }

    @Test func theCaretIsBlueOnlyWhileListening() throws {
        let view = VoiceLineView(frame: NSRect(x: 0, y: 0, width: 400, height: 40))
        func ink(_ stage: VoiceLook.Stage) throws -> [CGFloat] {
            view.look = VoiceLook(stage: stage, text: "好")
            view.advance(by: 1.0 / 60, moves: true)
            let color = try #require(view.caret.backgroundColor.flatMap(NSColor.init(cgColor:))?.usingColorSpace(.sRGB))
            return [color.redComponent, color.greenComponent, color.blueComponent]
        }
        let blue = try ink(.hearing), idle = try ink(.idle), settling = try ink(.settling), placed = try ink(.placed)
        #expect(blue[2] > blue[1] && blue[1] > blue[0] + 0.2)
        #expect(idle == settling && idle != blue && placed[1] > placed[0])
    }

    @Test func theLevelIsAskedForOnlyWhileListening() {
        let view = VoiceLineView(frame: NSRect(x: 0, y: 0, width: 400, height: 40))
        var asked = 0
        view.level = {
            asked += 1
            return 0.5
        }
        for stage in [VoiceLook.Stage.idle, .settling, .placed, .kept] {
            view.look = VoiceLook(stage: stage, text: "好")
            view.advance(by: 1.0 / 60, moves: true)
        }
        #expect(asked == 0)
        view.look = VoiceLook(stage: .hearing)
        view.advance(by: 1.0 / 60, moves: true)
        #expect(asked == 1)
    }

    @Test(arguments: [true, false]) func theLightShowsOnlyThroughGlass(seesThrough: Bool) {
        let view = VoiceLineView(frame: NSRect(x: 0, y: 0, width: 400, height: 40))
        view.display = { VoiceDisplay(seesThrough: seesThrough, moves: false) }
        view.look = VoiceLook(stage: .hearing, text: "好")
        view.advance(by: 1.0 / 60, moves: false)
        #expect(view.light.isHidden && view.hearingLight.isHidden == !seesThrough)
        #expect(view.caret.backgroundColor != nil && view.words.width > 0)
        if seesThrough { #expect(abs(view.hearingLight.frame.minX + 16 - (200 - view.line.width / 2 + view.line.caretX)) < 0.01) }
    }

    @Test func theLightIsBlueOnlyWhileListening() {
        let view = VoiceLineView(frame: NSRect(x: 0, y: 0, width: 400, height: 40))
        view.display = { VoiceDisplay(seesThrough: true, moves: false) }
        for stage in [VoiceLook.Stage.hearing, .idle, .settling, .placed, .kept] {
            view.look = VoiceLook(stage: stage, text: "好")
            view.advance(by: 1.0 / 60, moves: false)
            #expect(view.hearingLight.isHidden == (stage != .hearing) && view.light.isHidden == (stage == .hearing))
        }
        for dark in [true, false] {
            let blue = PanelLight.Ground.hearing(dark: dark)
            for color in [blue.near, blue.far] { #expect(color.blue > color.green && color.green > color.red + 0.15) }
        }
    }

    @Test func outsideAWindowNothingRuns() {
        let view = VoiceLineView(frame: NSRect(x: 0, y: 0, width: 400, height: 40))
        view.look = VoiceLook(stage: .hearing)
        #expect(view.isResting)
    }
}
