enum PanelSettingsButtonProgram {
    static let source = #"""
    import AllInOneIMECore
    import AppKit

    @MainActor enum Check {
        static var failures = 0
        static func expect(_ condition: Bool, _ message: @autoclosure () -> String) {
            if !condition {
                failures += 1
                if failures <= 40 { print("FAIL: " + message()) }
            }
        }
    }

    @MainActor func expect(_ condition: Bool, _ message: @autoclosure () -> String) { Check.expect(condition, message()) }

    @MainActor enum Words {
        static var tables: [String: [String: String]] = [:]
        static let languages = ["en", "zh", "de", "fr", "es", "pt-BR", "ja", "ko", "zh-Hant"]
        static let footers: [(key: String, chinese: String)] = [
            ("%@ do it · ↑↓ choose · Esc as typed", "⏎ 执行 · ↑↓ 选择 · Esc 按原样"),
            ("Type a command's name, or what you want · %@ / Tab pick · ↑↓ choose · Esc cancel",
             "输入指令名或想做的事 · ⏎ / Tab 选 · ↑↓ 选择 · Esc 取消"),
            ("%@ open · Tab complete path · ↑↓ choose · %@ copy path · Esc cancel",
             "⏎ 打开 · Tab 补全路径 · ↑↓ 选择 · ⌘C 复制路径 · Esc 取消"),
            ("Space picks a word · %@ do the highlighted row · ↑↓ choose", "空格 选词 · ⏎ 执行高亮行 · ↑↓ 选择")]

        static func load(_ path: String) {
            guard let data = FileManager.default.contents(atPath: path),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let strings = root["strings"] as? [String: Any] else { print("FAIL: no catalog at \(path)"); exit(2) }
            for (key, value) in strings {
                guard let entry = value as? [String: Any], let all = entry["localizations"] as? [String: Any] else { continue }
                for (language, localized) in all {
                    guard let unit = (localized as? [String: Any])?["stringUnit"] as? [String: Any],
                          let text = unit["value"] as? String else { continue }
                    tables[language, default: [:]][key] = text
                }
            }
            UIText.useCatalog(tables, preferred: ["en"])
        }

        static func text(_ key: String, _ chinese: String, _ language: String) -> String {
            if language == "zh" { return chinese }
            if language == "en" { return key.replacingOccurrences(of: "%@", with: "⏎") }
            guard let found = tables[language]?[key] else {
                expect(false, "\(language) has no translation of \(key)")
                return key
            }
            return found.replacingOccurrences(of: "%1$@", with: "⏎").replacingOccurrences(of: "%2$@", with: "⌘C")
                .replacingOccurrences(of: "%@", with: "⏎")
        }

        static func footer(_ index: Int, _ language: String) -> String { text(footers[index].key, footers[index].chinese, language) }

        static func settings(_ language: String) -> String { text("AllInOneIME Settings", "AllInOneIME 设置", language) }
    }

    @MainActor final class Calls {
        var settings = 0
        var others: [String] = []
    }

    @MainActor struct Host {
        let view = CandidateView()
        let window: NSWindow
        let calls = Calls()

        init(_ model: PanelModel, dark: Bool = false, width: CGFloat = 0) {
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.borderless],
                              backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.appearance = appearance
            view.appearance = appearance
            view.minimumWidth = width
            window.contentView = NSView()
            window.contentView?.addSubview(view)
            set(model)
            let calls = self.calls
            view.pointer.take(by: view, .init(
                select: { calls.others.append("select \($0)") }, delete: { calls.others.append("delete \($0)") },
                scroll: { calls.others.append("scroll \($0)") }, chip: { _ in calls.others.append("chip") },
                handoff: { calls.others.append("handoff \($0)") }, caret: { calls.others.append("caret \($0)") },
                text: { _ in calls.others.append("text") }, settings: { calls.settings += 1 }))
        }

        func set(_ model: PanelModel) {
            view.model = model
            view.frame = NSRect(origin: .zero, size: view.contentSize)
        }

        func event(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }

        func click(_ point: NSPoint) { view.mouseDown(with: event(.leftMouseDown, point)) }
        func move(_ point: NSPoint) { view.mouseMoved(with: event(.mouseMoved, point)) }

        func leave() {
            view.mouseExited(with: NSEvent.enterExitEvent(with: .mouseExited, location: NSPoint(x: -20, y: -20), modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!)
        }

        func render() -> NSBitmapImageRep {
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            return rep
        }

        func sharpRender() -> NSBitmapImageRep {
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(view.bounds.width * 2)),
                pixelsHigh: Int(ceil(view.bounds.height * 2)), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            rep.size = view.bounds.size
            view.cacheDisplay(in: view.bounds, to: rep)
            return rep
        }

        func color(_ rep: NSBitmapImageRep, _ point: NSPoint) -> [CGFloat] {
            let scale = CGFloat(rep.pixelsWide) / view.bounds.width
            let x = min(max(Int(point.x * scale), 0), rep.pixelsWide - 1), y = min(max(Int(point.y * scale), 0), rep.pixelsHigh - 1)
            guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return [0, 0, 0, 0] }
            return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
        }

        func pixels(_ rep: NSBitmapImageRep, _ area: NSRect) -> [[CGFloat]] {
            let step = view.bounds.width / CGFloat(rep.pixelsWide)
            var found: [[CGFloat]] = []
            for y in stride(from: area.minY + step / 2, to: area.maxY, by: step) {
                for x in stride(from: area.minX + step / 2, to: area.maxX, by: step) { found.append(color(rep, NSPoint(x: x, y: y))) }
            }
            return found
        }

        var buttons: [NSAccessibilityElement] {
            (view.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }.filter { $0.accessibilityRole() == .button }
        }
    }

    @MainActor enum Models {
        static let rows = [PanelModel.Row(label: "1", text: "a", kind: .candidate),
                           PanelModel.Row(label: "2", text: "b", kind: .candidate)]

        static func gear(_ model: PanelModel) -> PanelModel {
            var model = model
            model.showsSettings = true
            return model
        }

        static var plain: PanelModel { PanelModel(rows: rows, highlighted: 0, footer: "ab") }

        static func hinted(_ language: String, _ footer: Int) -> PanelModel {
            PanelModel(rows: rows, highlighted: 0, footer: Words.footer(footer, language), detail: "1–7 / 23")
        }

        static func noted(_ language: String, _ footer: Int) -> PanelModel {
            PanelModel(rows: rows, highlighted: 0, hints: PanelModel(footer: Words.footer(footer, language)).footerHints.hints,
                       note: Words.text("choose", "选择", language))
        }

        static var bare: [(String, PanelModel)] {
            [("rows only", PanelModel(rows: rows, highlighted: 0)),
             ("key hints off", PanelModel(rows: rows, highlighted: 0, footer: Words.footer(0, "en")).withoutKeyHints),
             ("key hints off with detail", hintedOff),
             ("no rows", PanelModel())]
        }

        static var hintedOff: PanelModel { hinted("en", 1).withoutKeyHints }

        static var various: [(String, PanelModel)] {
            [("plain footer", plain), ("hints and detail", hinted("en", 0)), ("note", noted("en", 0))] + bare
        }
    }

    @MainActor enum Scenario {
        static let inset = CandidateView.Metrics.padding + CandidateView.Metrics.rowInsetX

        static func centre(_ rect: NSRect) -> NSPoint { NSPoint(x: rect.midX, y: rect.midY) }

        static func differs(_ a: [CGFloat], _ b: [CGFloat], by tolerance: CGFloat = 0.02) -> Bool {
            zip(a, b).contains { abs($0 - $1) > tolerance }
        }

        static func absent() {
            for (name, model) in Models.various {
                let fresh = Host(model)
                expect(fresh.view.settingsFrame == nil, "\(name): settingsFrame without showsSettings")
                expect(fresh.view.settingsIconFrame == nil, "\(name): settingsIconFrame without showsSettings")
                expect(!fresh.view.hoveredSettings, "\(name): hovered without a gear")
                expect(fresh.buttons.isEmpty, "\(name): a button without a gear")
                let size = fresh.view.contentSize
                let hasFooter = !model.footer.isEmpty || !model.hints.isEmpty || model.note != nil || model.detail != nil
                if hasFooter {
                    let width = max(CandidateView.Metrics.minWidth, ceil(footerWidth(model)) + 2 * inset)
                    expect(abs(size.width - width) <= 1, "\(name): width \(size.width) without the gear, \(width) before")
                    let height = fresh.view.footerY + 1 + CandidateView.Metrics.footerGap + CandidateView.Metrics.smallKeycapHeight
                        + CandidateView.Metrics.padding
                    expect(abs(size.height - height) <= 1, "\(name): height \(size.height) without the gear, \(height) before")
                }
                let toggled = Host(Models.gear(model))
                toggled.set(model)
                expect(toggled.view.contentSize == size, "\(name): size after a gear \(toggled.view.contentSize), never with one \(size)")
            }
        }

        static func footerWidth(_ model: PanelModel) -> CGFloat {
            let (note, hints) = model.footerHints
            func wide(_ text: String, _ font: NSFont) -> CGFloat {
                ceil((text as NSString).size(withAttributes: [.font: font]).width)
            }
            var width: CGFloat = 0
            if hints.isEmpty && note == nil {
                if !model.footer.isEmpty { width = wide(model.footer, CandidateView.Fonts.footer) }
            } else {
                if let note { width += wide(note, CandidateView.Fonts.footer) + CandidateView.Metrics.hintGap }
                width += hints.map(CandidateView.hintWidth).reduce(0, +) + CGFloat(max(hints.count - 1, 0)) * CandidateView.Metrics.hintGap
            }
            if let detail = model.detail { width += wide(detail, CandidateView.Fonts.detail) + 16 }
            return width
        }

        static func placed(_ host: Host, _ name: String) {
            let view = host.view
            guard let frame = view.settingsFrame, let icon = view.settingsIconFrame else {
                expect(false, "\(name): no settingsFrame or settingsIconFrame")
                return
            }
            expect(frame.width >= 24 && frame.height >= 24, "\(name): click area \(frame)")
            expect(view.bounds.contains(frame), "\(name): click area \(frame) outside \(view.bounds)")
            expect(view.footerY > 0 && frame.minY >= view.footerY && frame.maxY <= view.bounds.height,
                   "\(name): click area \(frame) not in the footer below \(view.footerY), height \(view.bounds.height)")
            expect(frame.contains(icon), "\(name): icon \(icon) not inside \(frame)")
            expect(abs(icon.maxX - (view.bounds.width - inset)) <= 1, "\(name): icon \(icon) right edge, width \(view.bounds.width)")
            expect(icon.height >= 13 && icon.height <= 19, "\(name): icon height \(icon.height)")
            let line = view.footerY + 1 + CandidateView.Metrics.footerGap + CandidateView.Metrics.smallKeycapHeight / 2
            expect(abs(icon.midY - line) <= 1, "\(name): icon middle \(icon.midY), footer line \(line)")
            if let last = view.rowFrame(view.model.rows.count - 1) {
                expect(frame.minY >= last.maxY, "\(name): click area \(frame) over the last row \(last)")
            }
        }

        static func geometry() {
            for (name, model) in Models.various {
                placed(Host(Models.gear(model)), name)
                placed(Host(Models.gear(model), width: 520), name + ", wide")
            }
            expect(Models.hintedOff.showsSettings == false, "a model starts without the gear")
            expect(Models.gear(Models.hinted("en", 0)).withoutKeyHints.showsSettings, "without key hints the gear stays")
        }

        static func clear(_ model: PanelModel, _ name: String) {
            let host = Host(Models.gear(model))
            placed(host, name)
            guard let frame = host.view.settingsFrame else { return }
            let end = inset + footerWidth(model)
            expect(end <= frame.minX + 0.5, "\(name): footer ends at \(end), the gear starts at \(frame.minX), width \(host.view.bounds.width)")
        }

        static func narrow() {
            for language in Words.languages {
                UIText.choice = language
                for index in Words.footers.indices {
                    clear(Models.hinted(language, index), "\(language) footer \(index) with hints and detail")
                    clear(Models.noted(language, index), "\(language) footer \(index) with a note")
                    var detailed = Models.noted(language, index)
                    detailed.detail = "1–7 / 23"
                    clear(detailed, "\(language) footer \(index) with a note and detail")
                }
                let words = Words.text("choose", "选择", language)
                clear(PanelModel(rows: Models.rows, footer: words), "\(language) plain footer")
                clear(PanelModel(rows: Models.rows, footer: words, detail: "1–7 / 23"), "\(language) plain footer and detail")
            }
            for length in 1...60 {
                let long = String(repeating: "m", count: length)
                clear(PanelModel(rows: Models.rows, footer: long), "plain footer of \(length)")
                clear(PanelModel(rows: Models.rows, footer: long, detail: "1–7 / 23"), "footer of \(length) and detail")
            }
        }

        static func ink(dark: Bool) {
            let look = dark ? "dark" : "light"
            let host = Host(Models.gear(PanelModel(rows: Models.rows, highlighted: 0, detail: "1–7 / 23")), dark: dark)
            guard let frame = host.view.settingsFrame, let icon = host.view.settingsIconFrame else {
                expect(false, "\(look): no gear with a detail")
                return
            }
            let rep = host.sharpRender()
            let line = host.view.footerY + 1 + CandidateView.Metrics.footerGap
            let text = NSRect(x: inset, y: line, width: frame.minX - inset, height: CandidateView.Metrics.smallKeycapHeight)
            func shade(_ c: [CGFloat]) -> CGFloat {
                (0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]) * c[3] + (dark ? 0 : 1) * (1 - c[3])
            }
            let background = shade(host.color(rep, NSPoint(x: text.minX + 1, y: text.midY)))
            func strongest(_ area: NSRect) -> CGFloat {
                host.pixels(rep, area).map { abs(shade($0) - background) }.max() ?? 0
            }
            let gear = strongest(icon), detail = strongest(text)
            expect(detail > 0.1, "\(look): no detail text found, contrast \(detail)")
            expect(gear >= detail * 0.85 && gear <= detail * 1.15,
                   "\(look): the gear's strongest contrast \(gear), the detail text's \(detail)")
        }

        static func pixels() {
            for dark in [false, true] {
                let look = dark ? "dark" : "light"
                ink(dark: dark)
                let with = Host(Models.gear(Models.plain), dark: dark), without = Host(Models.plain, dark: dark)
                guard let frame = with.view.settingsFrame, let icon = with.view.settingsIconFrame else {
                    expect(false, "\(look): no gear")
                    continue
                }
                expect(with.view.bounds.size == without.view.bounds.size, "\(look): a short footer keeps its size with the gear")
                let drawn = with.render(), bare = without.render()
                let shown = with.pixels(drawn, icon), behind = without.pixels(bare, icon)
                let inked = zip(shown, behind).filter { differs($0, $1, by: 0.08) }.count
                expect(shown.count == behind.count && inked >= shown.count / 20, "\(look): only \(inked) of \(shown.count) icon pixels drawn")
                if !dark {
                    let coloured = shown.filter { ($0[0..<3].max() ?? 0) - ($0[0..<3].min() ?? 0) > 0.08 }.count
                    expect(coloured == 0, "light: \(coloured) icon pixels are not grey")
                }
                for point in around(frame) {
                    let a = with.color(drawn, point), b = without.color(bare, point)
                    expect(!differs(a, b), "\(look): at rest \(point) is \(a), the background is \(b): a border or fill")
                }
                for language in Words.languages {
                    UIText.choice = language
                    for index in Words.footers.indices {
                        let full = Models.gear(Models.hinted(language, index))
                        let first = Host(full, dark: dark)
                        var empty = full
                        (empty.footer, empty.hints, empty.note, empty.detail) = ("", [], nil, nil)
                        let second = Host(empty, dark: dark, width: first.view.bounds.width)
                        guard let area = first.view.settingsFrame else { expect(false, "\(language): no gear"); continue }
                        expect(second.view.settingsFrame == area, "\(language) \(index): the gear moves with the footer's text")
                        let a = first.pixels(first.render(), area), b = second.pixels(second.render(), area)
                        let over = zip(a, b).filter { differs($0, $1) }.count
                        expect(a.count == b.count && over == 0, "\(look) \(language) footer \(index): \(over) pixels of text in the gear's area")
                    }
                }
                UIText.choice = "en"
            }
        }

        static func around(_ frame: NSRect) -> [NSPoint] {
            [NSPoint(x: frame.minX + 1.5, y: frame.midY), NSPoint(x: frame.midX, y: frame.minY + 1.5),
             NSPoint(x: frame.midX, y: frame.maxY - 1.5)]
        }

        static func corners(_ frame: NSRect) -> [NSPoint] {
            let inner = frame.insetBy(dx: 1, dy: 1)
            return [NSPoint(x: inner.minX, y: inner.minY), NSPoint(x: inner.maxX, y: inner.minY),
                    NSPoint(x: inner.minX, y: inner.maxY), NSPoint(x: inner.maxX, y: inner.maxY)]
        }

        static func hover() {
            for dark in [false, true] {
                let look = dark ? "dark" : "light"
                let host = Host(Models.gear(Models.plain), dark: dark)
                guard let frame = host.view.settingsFrame else { expect(false, "\(look): no gear"); continue }
                let resting = host.render()
                let without = Host(Models.plain, dark: dark)
                let bare = without.render()
                for point in corners(frame) {
                    expect(!differs(host.color(resting, point), without.color(bare, point)), "\(look): corner \(point) drawn at rest")
                }
                expect(!host.view.hoveredSettings, "\(look): hovered before the pointer came")
                func changed() -> Bool {
                    let now = host.render()
                    return around(frame).allSatisfy { differs(host.color(now, $0), host.color(resting, $0), by: 0.008) }
                }
                func same() -> Bool {
                    let now = host.render()
                    return around(frame).allSatisfy { !differs(host.color(now, $0), host.color(resting, $0), by: 0.008) }
                }
                for point in [centre(frame)] + corners(frame) {
                    host.move(point)
                    expect(host.view.hoveredSettings, "\(look): not hovered at \(point) in \(frame)")
                    expect(host.view.hovered == nil, "\(look): a row hovered at the gear")
                }
                expect(changed(), "\(look): no background while hovered")
                host.move(NSPoint(x: frame.minX - 3, y: frame.midY))
                expect(!host.view.hoveredSettings, "\(look): still hovered beside the gear")
                expect(same(), "\(look): the background stays after the pointer moved out")
                host.move(centre(frame))
                host.leave()
                expect(!host.view.hoveredSettings, "\(look): still hovered after mouseExited")
                expect(same(), "\(look): the background stays after mouseExited")
                expect(host.calls.settings == 0, "\(look): hovering opened settings")
            }
        }

        static func click() {
            var composed = Models.hinted("en", 0)
            composed.input = .init(prompt: "@", text: "set", caret: 3)
            composed.chip = .init(source: "中", target: "EN")
            for (name, model) in Models.various + [("input and chip", composed)] {
                let host = Host(Models.gear(model))
                guard let frame = host.view.settingsFrame else { expect(false, "\(name): no gear"); continue }
                var count = 0
                for point in [centre(frame)] + corners(frame) {
                    host.click(point)
                    count += 1
                    expect(host.calls.settings == count, "\(name): \(host.calls.settings) calls after \(count) clicks, at \(point)")
                    expect(host.view.row(at: point) == nil, "\(name): a row at \(point) in the gear")
                }
                expect(host.calls.others.isEmpty, "\(name): a click on the gear also called \(host.calls.others)")
                var elsewhere = [NSPoint(x: frame.minX - 3, y: frame.midY), NSPoint(x: inset + 2, y: frame.midY),
                                 NSPoint(x: host.view.bounds.midX, y: 2), NSPoint(x: frame.midX, y: frame.minY - 3)]
                elsewhere += model.rows.indices.compactMap { host.view.rowFrame($0).map(centre) }
                elsewhere += model.rows.indices.compactMap { host.view.rowFrame($0).map { NSPoint(x: frame.midX, y: $0.midY) } }
                for point in elsewhere where !frame.contains(point) {
                    host.click(point)
                    expect(host.calls.settings == count, "\(name): a click at \(point) outside \(frame) opened settings")
                }
                if !model.rows.isEmpty {
                    expect(host.calls.others.contains("select 0") && host.calls.others.contains("select 1"),
                           "\(name): rows are still picked by a click: \(host.calls.others)")
                }
            }
            let none = Host(Models.plain)
            for x in stride(from: CGFloat(2), to: none.view.bounds.width, by: 4) {
                for y in stride(from: CGFloat(2), to: none.view.bounds.height, by: 4) { none.click(NSPoint(x: x, y: y)) }
            }
            expect(none.calls.settings == 0, "settings opened without a gear")
        }

        static func tooltip() {
            for language in Words.languages {
                UIText.choice = language
                let host = Host(Models.gear(Models.hinted(language, 0)))
                guard let frame = host.view.settingsFrame else { expect(false, "\(language): no gear"); continue }
                guard let owner = (host.view as Any) as? NSViewToolTipOwner else { expect(false, "no tooltip owner"); return }
                let said = owner.view(host.view, stringForToolTip: 0, point: centre(frame), userData: nil)
                expect(said == Words.settings(language), "\(language): tooltip \(said), expected \(Words.settings(language))")
            }
            expect(Words.settings("en") == "AllInOneIME Settings" && Words.settings("zh") == "AllInOneIME 设置", "the names")
        }

        static func accessibility() {
            for language in Words.languages {
                UIText.choice = language
                for (name, model) in [("hints", Models.hinted(language, 0)), ("key hints off", Models.hinted(language, 0).withoutKeyHints),
                                      ("rows only", PanelModel(rows: Models.rows, highlighted: 1))] {
                    let what = "\(language) \(name)"
                    let host = Host(Models.gear(model))
                    guard let frame = host.view.settingsFrame else { expect(false, "\(what): no gear"); continue }
                    let buttons = host.buttons
                    expect(buttons.count == 1, "\(what): \(buttons.count) buttons")
                    let rows = (host.view.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }
                        .filter { $0.accessibilityRole() == .row }
                    expect(rows.count == 2, "\(what): \(rows.count) rows")
                    expect(rows.map { $0.isAccessibilitySelected() } == [model.highlighted == 0, model.highlighted == 1],
                           "\(what): the selection")
                    guard let button = buttons.first else { continue }
                    expect(button.accessibilityLabel() == Words.settings(language), "\(what): label \(button.accessibilityLabel() ?? "nil")")
                    let found = button.accessibilityFrameInParentSpace()
                    let wanted = NSRect(x: frame.minX, y: host.view.bounds.height - frame.maxY, width: frame.width, height: frame.height)
                    expect(abs(found.minX - wanted.minX) <= 0.5 && abs(found.minY - wanted.minY) <= 0.5
                        && abs(found.width - wanted.width) <= 0.5 && abs(found.height - wanted.height) <= 0.5,
                           "\(what): button frame \(found), click area in parent space \(wanted)")
                    expect(button.accessibilityPerformPress(), "\(what): press refused")
                    expect(host.calls.settings == 1 && host.calls.others.isEmpty,
                           "\(what): press called settings \(host.calls.settings) times and \(host.calls.others)")
                }
            }
        }

        static func removed() {
            for (name, model) in Models.various {
                let host = Host(Models.gear(model))
                guard let frame = host.view.settingsFrame else { expect(false, "\(name): no gear"); continue }
                expect(host.buttons.count == 1, "\(name): no button before")
                host.move(centre(frame))
                expect(host.view.hoveredSettings, "\(name): not hovered before")
                host.set(model)
                expect(host.view.settingsFrame == nil, "\(name): the frame stays")
                expect(host.view.settingsIconFrame == nil, "\(name): the icon's frame stays")
                expect(!host.view.hoveredSettings, "\(name): the hover stays")
                expect(host.buttons.isEmpty, "\(name): the button stays")
                host.click(centre(frame))
                expect(host.calls.settings == 0, "\(name): a click where the gear was opens settings")
                host.move(centre(frame))
                expect(!host.view.hoveredSettings, "\(name): hovers where the gear was")
            }
        }
    }

    @main struct Main {
        @MainActor static func main() {
            _ = NSApplication.shared
            let arguments = Array(CommandLine.arguments.dropFirst())
            guard arguments.count == 2 else { exit(2) }
            Words.load(arguments[1])
            UIText.choice = "en"
            switch arguments[0] {
            case "absent": Scenario.absent()
            case "geometry": Scenario.geometry()
            case "narrow": Scenario.narrow()
            case "pixels": Scenario.pixels()
            case "hover": Scenario.hover()
            case "click": Scenario.click()
            case "tooltip": Scenario.tooltip()
            case "accessibility": Scenario.accessibility()
            case "removed": Scenario.removed()
            default: expect(false, "unknown scenario")
            }
            if Check.failures == 0 { print("SETTINGS BUTTON PASS \(arguments[0])") } else { print("\(Check.failures) failures"); exit(1) }
        }
    }
    """#
}
