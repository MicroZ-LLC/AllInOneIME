import Foundation
import Testing

struct NewMarksTests {
    static let rules = Result { try SettingsOffMainTests.run("newsRules") }
    static let drawn = Result { try SettingsOffMainTests.run("newsDrawn") }

    private func lines(_ output: Result<String, any Error>) throws -> [String] { try output.get().split(separator: "\n").map(String.init) }

    private func expect(_ line: String, in output: Result<String, any Error> = rules) throws {
        let lines = try lines(output)
        #expect(lines.contains(line), "\(lines)")
    }

    @Test func withTheTrialOffNothingIsMarkedOrKept() throws {
        try expect("OFF marked=0 kept=false told=[]")
        try expect("DRAWN off icon=0 gear=0 panel=0 sidebar=0 compact=0 inputs=0", in: Self.drawn)
    }

    @Test func turningItOnMarksWhatIsNewEverywhereItLeads() throws {
        try expect("ON marked=1 kept=true told=[true]")
        try expect("LEADS sidebar=common page=inputs")
        try expect("DRAWN on icon=1 gear=1 panel=1 sidebar=1 compact=1 inputs=1", in: Self.drawn)
    }

    @Test func turningItOffTakesTheMarksAway() throws {
        try expect("OFFAGAIN marked=0 told=[true, false]")
        try expect("DRAWN again icon=0 gear=0 panel=0 sidebar=0 compact=0 inputs=0", in: Self.drawn)
    }

    @Test func thePanelsSettingsButtonSaysThereIsSomethingNew() throws {
        try expect("SPOKEN off AllInOneIME 设置", in: Self.drawn)
        try expect("SPOKEN on AllInOneIME 设置：新功能", in: Self.drawn)
        try expect("SPOKEN again AllInOneIME 设置", in: Self.drawn)
    }

    @Test func lookingAtItOnceIsEnough() throws {
        try expect("LOOKED before=1 open=true after=0")
        try expect("RESTARTED marked=0")
    }

    @Test(arguments: [
        "fresh install: 0, restarted: 0", "fresh install, settings synced in: 0, restarted: 0", "upgraded, start window never closed: 1, restarted: 1",
        "upgraded, start window closed: 1, restarted: 1", "upgraded, settings synced in: 1, restarted: 1"
    ])
    func onlyAFreshInstallMarksNothing(_ line: String) throws { try expect(line) }

    @Test func openingTheStartWindowFromSettingsIsNotAFreshInstall() throws {
        try expect("START opened from Settings: 1, shown after an install: 0")
    }

    @Test func aMarkGoesByItselfAfterTwoWeeks() throws {
        try expect("DAYS 13=1 14=0")
        try expect("ENDING before=1 after=0")
    }

    @Test func itsPagesPublishOnTheMainThread() throws {
        for output in [Self.rules, Self.drawn] {
            let lines = try lines(output)
            #expect(!lines.contains { $0.hasPrefix("OFFMAIN") || $0.hasPrefix("EXCEPTION") }, "\(lines)")
            #expect(lines.last == "DONE", "\(lines)")
        }
    }

    static let childSource = #"""
        import AllInOneIMECore
        import AllInOneIMEMac
        import AppKit
        import SwiftUI

        @MainActor
        final class ToldNews { var all: [Bool] = [] }

        @MainActor
        enum NewMarksChild {
            static let say = SettingsOffMainChild.say
            static let pump = SettingsOffMainChild.pump

            static var tries: Config {
                var config = Config.default
                config.setTrial(.newMarks, on: true)
                return config
            }

            static let pictures = ProcessInfo.processInfo.environment["NEW_MARKS_PICTURES"].map { URL(fileURLWithPath: $0) }

            static func drawing(_ model: SettingsModel) {
                let began = Date()
                UIText.choice = "zh"
                UserDefaults.standard.removeObject(forKey: NewFeatures.key)
                UserDefaults.standard.removeObject(forKey: StartWindow.seenKey)
                MenuBarIcon.shared.apply(true)
                NewFeatures.shared.follow(.default)
                draw(model, "off")
                NewFeatures.shared.follow(tries)
                draw(model, "on")
                if pictures != nil { draw(model, "dark", dark: true) }
                NewFeatures.shared.follow(.default)
                draw(model, "again")
                MenuBarIcon.shared.apply(false)
                say("TOOK \(Int(Date().timeIntervalSince(began))) s")
            }

            static func store() -> UserDefaults {
                let name = "new-marks-\(UUID().uuidString)"
                let defaults = UserDefaults(suiteName: name) ?? .standard
                defaults.removePersistentDomain(forName: name)
                return defaults
            }

            static func rules() {
                let defaults = store(), told = ToldNews()
                let news = NewFeatures(defaults: defaults, tell: { told.all.append($0) })
                news.follow(.default)
                say("OFF marked=\(news.marked.count) kept=\(defaults.object(forKey: NewFeatures.key) != nil) told=\(told.all)")
                news.follow(tries)
                say("ON marked=\(news.marked.count) kept=\(defaults.object(forKey: NewFeatures.key) != nil) told=\(told.all)")
                let sidebar = SettingsPage.sidebar.filter(news.leads(toSidebar:)).map(\.rawValue).joined(separator: ",")
                let pages = SettingsPage.allCases.filter(news.leads(to:)).map(\.rawValue).joined(separator: ",")
                say("LEADS sidebar=\(sidebar) page=\(pages)")
                news.follow(.default)
                say("OFFAGAIN marked=\(news.marked.count) told=\(told.all)")

                install("fresh install", startShown: true)
                install("fresh install, settings synced in", startShown: true, synced: true)
                install("upgraded, start window never closed")
                install("upgraded, start window closed", startClosed: true)
                install("upgraded, settings synced in", synced: true)
                startWindow()

                var day = 0
                let begins = Date(timeIntervalSince1970: 1_800_000_000)
                let later = NewFeatures(defaults: store(), now: { begins.addingTimeInterval(Double(day) * 86_400) }, tell: { _ in })
                later.follow(tries)
                day = 13
                later.follow(tries)
                let thirteen = later.marked.count
                day = 14
                later.follow(tries)
                say("DAYS 13=\(thirteen) 14=\(later.marked.count)")

                let ending = store()
                let began = Date().addingTimeInterval(1.5 - NewFeatureMarks.lifetime)
                ending.set([NewFeature.translateAsYouType.rawValue: began], forKey: NewFeatures.key)
                let last = NewFeatures(defaults: ending, tell: { _ in })
                last.follow(tries)
                let before = last.marked.count
                pump(3)
                say("ENDING before=\(before) after=\(last.marked.count)")
            }

            static func startWindow() {
                func marked() -> Int {
                    let news = NewFeatures(defaults: store(), tell: { _ in })
                    news.follow(tries)
                    return news.marked.count
                }
                UserDefaults.standard.removeObject(forKey: StartWindow.seenKey)
                StartWindow.open()
                let played = marked()
                StartWindow.show()
                say("START opened from Settings: \(played), shown after an install: \(marked())")
                StartWindow.close()
                pump(0.3)
            }

            static func install(_ name: String, startShown: Bool = false, startClosed: Bool = false, synced: Bool = false) {
                let defaults = store()
                if startClosed { StartWindow.markSeen(defaults) }
                func launched(startShown: Bool) -> Int {
                    let news = NewFeatures(defaults: defaults, settingUp: { StartWindow.isSettingUp(defaults, shownAfterInstall: startShown) }, tell: { _ in })
                    news.follow(tries)
                    if synced {
                        var arrived = tries
                        arrived.menuBarIcon.toggle()
                        news.follow(arrived)
                    }
                    return news.marked.count
                }
                say("\(name): \(launched(startShown: startShown)), restarted: \(launched(startShown: false))")
            }

            static func looking() {
                let defaults = store()
                let news = NewFeatures(defaults: defaults, tell: { _ in })
                news.follow(tries)
                let before = news.marked.count, hover = HoverOpening()
                guard let help = SettingsSpot.translateAsYouType.help else { return say("LOOKED no help") }
                let window = shown(HelpMark(help: help, hover: hover, news: news).frame(width: 60, height: 60), NSSize(width: 60, height: 60))
                pump(0.3)
                hover.show()
                pump(0.5)
                say("LOOKED before=\(before) open=\(hover.open) after=\(news.marked.count)")
                hover.leave()
                pump(0.5)
                window.close()
                let again = NewFeatures(defaults: defaults, tell: { _ in })
                again.follow(tries)
                say("RESTARTED marked=\(again.marked.count)")
            }

            static func shown(_ view: some View, _ size: NSSize) -> NSWindow {
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
                window.contentView = NSHostingView(rootView: view)
                hide(window)
                return window
            }

            static func hide(_ window: NSWindow) {
                window.isReleasedWhenClosed = false
                window.alphaValue = 0
                window.orderFrontRegardless()
            }

            static func draw(_ model: SettingsModel, _ state: String, dark: Bool = false) {
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                pump(0.3)
                let icon = marks(NSApp.windows.lazy.compactMap { $0.contentView.flatMap(statusButton) }.first, "icon-\(state)")
                let panel = FloatingPanel(sources: PanelStandIns().sources)
                let gear = shown(WeekAndSettings(panel: panel, gap: FloatingPanelView.gap).frame(width: 364, height: 48), NSSize(width: 364, height: 48))
                gear.appearance = appearance
                pump(0.5)
                let gearMarks = marks(gear.contentView, "gear-\(state)")
                gear.close()
                let list = candidates(appearance), panelMarks = marks(list, "panel-\(state)")
                say("SPOKEN \(state) \((list.accessibilityChildren()?.last as? NSAccessibilityElement)?.accessibilityLabel() ?? "nothing")")
                func settings(_ page: SettingsPage, compact: Bool, _ name: String) -> Int {
                    let window = SettingsWindow.makeWindow(model, page: page, sidebar: SettingsSidebarModel(defaults: nil, compact: compact))
                    window.appearance = appearance
                    window.setContentSize(NSSize(width: 880, height: 620))
                    hide(window)
                    pump(1)
                    defer { window.close() }
                    return marks(window.contentView?.superview, "\(name)-\(state)")
                }
                let sidebar = settings(.common, compact: false, "typing")
                let compact = settings(.common, compact: true, "compact")
                let inputs = settings(.inputs, compact: false, "inputs")
                say("DRAWN \(state) icon=\(icon) gear=\(gearMarks) panel=\(panelMarks) sidebar=\(sidebar) compact=\(compact) inputs=\(inputs)")
            }

            static func candidates(_ appearance: NSAppearance?) -> CandidateView {
                let view = CandidateView()
                view.appearance = appearance
                var model = PanelModel(rows: [PanelModel.Row(label: "1", text: "你好", kind: .candidate)], highlighted: 0)
                model.showsSettings = true
                view.model = model
                view.frame = NSRect(origin: .zero, size: view.contentSize)
                view.ringShown(true)
                return view
            }

            static func statusButton(in view: NSView) -> NSView? {
                (view as? NSStatusBarButton) ?? view.subviews.lazy.compactMap(statusButton).first
            }

            static func marks(_ view: NSView?, _ name: String) -> Int {
                guard let view, let rep = sharp(view.bounds.size) else { return -1 }
                view.cacheDisplay(in: view.bounds, to: rep)
                if let pictures {
                    try? rep.representation(using: .png, properties: [:])?.write(to: pictures.appendingPathComponent(name + ".png"))
                }
                let blue = blues(rep)
                say("PIXELS \(name) \(blue)")
                return blue > 8 ? 1 : 0
            }

            static func sharp(_ size: NSSize) -> NSBitmapImageRep? {
                let scale = pictures == nil ? 1 : 2
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale, bitsPerSample: 8,
                                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
                rep?.size = size
                return rep
            }

            static func blues(_ rep: NSBitmapImageRep) -> Int {
                guard let bytes = rep.bitmapData else { return -1 }
                var count = 0
                for y in 0..<rep.pixelsHigh {
                    for x in 0..<rep.pixelsWide where isMark(bytes + y * rep.bytesPerRow + x * 4) { count += 1 }
                }
                return count
            }

            static func isMark(_ pixel: UnsafeMutablePointer<UInt8>) -> Bool {
                guard pixel[3] > 229 else { return false }
                let (red, green, blue) = (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
                return abs(red - 0x0A) + abs(green - 0x6C) + abs(blue - 0xFF) < 16 || abs(red - 0x5A) + abs(green - 0xA7) + abs(blue - 0xFF) < 16
            }
        }
        """#
}
