enum PanelChipAloneChild {
    static let child = RuleChild(of: "CandidatePanel.swift", "CandidatePanel+Cells.swift", "CandidatePanel+Chat.swift", "CandidatePanel+ChatSelection.swift",
                                 "CandidatePanel+ChatContinue.swift", "CommandIcons.swift", "LiveSettings.swift", program: program)

    static let program = #"""
    import AllInOneIMECore
    import AppKit

    \#(RuleChild.reporting)
    \#(models)
    \#(pictures)
    \#(scenarios)

    run([
        "gone": { place in MainActor.assumeIsolated { ChipPanel.inBothLanguages { ChipPanel.gone($0, place) } } },
        "grows": { place in MainActor.assumeIsolated { ChipPanel.inBothLanguages { ChipPanel.grows($0, place) } } },
        "stays": { part in MainActor.assumeIsolated { ChipPanel.inBothLanguages { ChipPanel.stays($0, part) } } },
        "drawn": { look in MainActor.assumeIsolated { ChipPanel.inBothLanguages { ChipPanel.drawn($0, look) } } },
        "clicks": { place in MainActor.assumeIsolated { ChipPanel.inBothLanguages { ChipPanel.clicks($0, place) } } },
    ])
    """#

    private static let models = #"""
    @MainActor
    enum ChipPanel {
        typealias Row = PanelModel.Row

        static let targets: [OutputLanguage] = [.english, OutputLanguage("zh-Hant"), OutputLanguage("pa")]

        static func inBothLanguages(_ see: (String) -> Void) {
            NSApplication.shared.setActivationPolicy(.prohibited)
            CandidateView.chatLook = ChatPanelLook()
            for language in ["zh-Hans", "en"] { see(language) }
        }

        static func chip(_ language: String, into target: OutputLanguage = .english, choices: [OutputLanguage]? = nil, notice: String? = nil) -> PanelModel {
            PanelPresenter.chipModel(TranslateMode.Chip(source: .chinese, target: target, choices: choices), notice: notice, language: language)
        }

        static func turnedOn(_ language: String) -> String {
            language == "en" ? "Translate as You Type on: Chinese → English · hold Shift again to turn off"
                : "边打边译 已开启：中文 → 英文 · 再长按 Shift 关闭"
        }

        static func noticed(_ language: String, into target: OutputLanguage = .english) -> PanelModel {
            chip(language, into: target, notice: turnedOn(language))
        }

        static func typing(_ language: String, into target: OutputLanguage = .english) -> PanelModel {
            var model = chip(language, into: target)
            model.rows = rows(["今天下午三点在公司楼下的咖啡店里见面", "今天"])
            model.highlighted = 0
            model.footer = language == "en" ? "Space picks · Return translates into English · Esc clears" : "空格 选词 · 回车 翻译成英文 · Esc 清除"
            return model
        }

        static func rows(_ texts: [String]) -> [Row] {
            texts.enumerated().map { Row(label: "\($0.offset + 1)", text: $0.element, kind: .candidate) }
        }

        static func models(_ language: String) -> [String: PanelModel] {
            let english = language == "en", rows = rows(["你", "好"])
            func with(_ change: (inout PanelModel) -> Void) -> PanelModel {
                var model = chip(language)
                change(&model)
                return model
            }
            return [
                "rows": with { $0.rows = rows },
                "row": with { ($0.rows, $0.horizontal) = (rows, true) },
                "footer": with { $0.footer = english ? "Esc cancel" : "Esc 取消" },
                "draft": with { $0.input = PanelModel.Input(text: "ni", caret: 2) },
                "candidates": with { $0.candidates = "1 你   2 好" },
                "languages": chip(language, choices: [.english, .japanese]),
                "header": with { $0.header = [english ? "1 picture" : "1 张图片"] },
                "waiting": with { $0.status = .loading(english ? "Translating…" : "翻译中…") },
                "shorter-notice": chip(language, notice: english ? "Copied" : "已复制"),
                "only-a-notice": PanelModel.notice(english ? "Copied" : "已复制"),
                "hints": with { $0.hints = [PanelModel.Hint("Esc", english ? "cancel" : "取消")] },
                "note": with { $0.note = english ? "Nothing leaves the Mac" : "内容不离开本机" },
                "detail": with { $0.detail = "1.2s" },
                "settings": with { $0.showsSettings = true },
                "handoff": with { $0.handoff = PanelModel.Handoff(title: english ? "Go on in" : "交给", choices: [.init(shortcut: "1", name: "Claude")]) },
                "rows-to-come": with { $0.pending = 2 },
            ]
        }

        static func anchor(_ place: String) -> NSRect {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            switch place {
            case "above": return NSRect(x: screen.midX.rounded(), y: screen.minY + 10, width: 1, height: 20)
            case "edge": return NSRect(x: screen.maxX - 90, y: screen.maxY - 150, width: 1, height: 20)
            default: return NSRect(x: screen.midX.rounded(), y: screen.maxY - 150, width: 1, height: 20)
            }
        }
    }
    """#

    private static let pictures = #"""
    struct Picture: Equatable {
        static let density = 2
        let wide: Int, high: Int
        let pixels: [UInt32]

        @MainActor init(_ view: CandidateView) {
            view.mouseExited(with: ChipPanel.event(.mouseMoved, view, at: .zero))
            (wide, high) = (Int(view.bounds.width) * Self.density, Int(view.bounds.height) * Self.density)
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                             isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: wide * 4, bitsPerPixel: 32),
                  let data = rep.bitmapData else { fatalError("no bitmap") }
            rep.size = view.bounds.size
            data.update(repeating: 0, count: rep.bytesPerRow * high)
            view.effectiveAppearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in: view.bounds, to: rep) }
            let count = wide * high
            pixels = (rep.bitmapData ?? data).withMemoryRebound(to: UInt32.self, capacity: count) { Array(UnsafeBufferPointer(start: $0, count: count)) }
        }

        func part(_ frame: NSRect) -> [UInt32] {
            let scale = CGFloat(Self.density), columns = Int(frame.minX * scale)..<min(Int(frame.maxX * scale), wide)
            return (Int(frame.minY * scale)..<min(Int(frame.maxY * scale), high)).flatMap { y in columns.map { pixels[y * wide + $0] } }
        }

        func changed(from other: Picture, outside frame: NSRect) -> Int {
            let scale = CGFloat(Self.density)
            return pixels.indices.count { at in
                pixels[at] != other.pixels[at] && !frame.contains(NSPoint(x: (CGFloat(at % wide) + 0.5) / scale, y: (CGFloat(at / wide) + 0.5) / scale))
            }
        }
    }
    """#

    private static let scenarios = #"""
    extension ChipPanel {
        final class Told { var parts: [CandidateView.ChipPart] = [] }

        static func fresh<Seen>(_ model: PanelModel, _ anchor: NSRect, _ look: NSAppearance? = nil, _ see: (CandidatePanel) -> Seen) -> Seen {
            let panel = CandidatePanel()
            panel.appearance = look
            panel.show(model, anchor: anchor)
            defer { away(panel) }
            return see(panel)
        }

        static func away(_ panel: CandidatePanel) {
            panel.hide()
            panel.orderOut(nil)
        }

        static func shown(_ panel: CandidatePanel, _ size: NSSize, _ what: String) {
            expect(panel.frame.size == size && panel.view.contentSize == size && panel.view.bounds.size == size,
                   "\(what): the window is \(panel.frame.size), laid out for \(panel.view.contentSize), the view \(panel.view.bounds.size), not \(size)")
        }

        static func event(_ type: NSEvent.EventType, _ view: CandidateView, at point: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: view.window?.windowNumber ?? 0,
                               context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }

        static func gone(_ language: String, _ place: String) {
            let anchor = anchor(place)
            for target in targets {
                let alone = chip(language, into: target), wanted = fresh(alone, anchor) { $0.frame }
                for (name, earlier) in [("a notice", noticed(language, into: target)), ("rows and a footer", typing(language, into: target))] {
                    let before = fresh(earlier, anchor) { $0.frame }, what = "\(language), \(place), into \(target.code), after \(name)"
                    expect(before.width > wanted.width + 100 && before.height > wanted.height, "premise: \(what): \(before.size), the chip alone \(wanted.size)")
                    let panel = CandidatePanel()
                    for round in 1...3 {
                        panel.show(earlier, anchor: anchor)
                        panel.show(alone, anchor: anchor)
                        shown(panel, wanted.size, "\(what), round \(round)")
                        expect(panel.frame == wanted, "\(what), round \(round): at \(panel.frame), the chip alone from the start is at \(wanted)")
                    }
                    panel.show(alone, anchor: anchor)
                    shown(panel, wanted.size, "\(what), shown once more")
                    away(panel)
                }
            }
        }

        static func grows(_ language: String, _ place: String) {
            let anchor = anchor(place), panel = CandidatePanel()
            for round in 1...3 {
                for target in targets {
                    for (model, what) in [(chip(language, into: target), "alone"), (noticed(language, into: target), "with a notice"),
                                          (chip(language, into: target), "alone again"), (typing(language, into: target), "with rows")] {
                        let wanted = fresh(model, anchor) { $0.frame.size }
                        panel.show(model, anchor: anchor)
                        shown(panel, wanted, "\(language), \(place), round \(round), into \(target.code), the chip \(what)")
                    }
                }
            }
            away(panel)
        }

        static func stays(_ language: String, _ part: String) {
            guard let made = models(language)[part] else { fatalError("no model \(part)") }
            var plain = made
            plain.chip = nil
            let shapes = made.chip == nil ? [(plain, "without a chip")] : [(made, "with the chip"), (plain, "without a chip")]
            for place in ["below", "above"] {
                let anchor = anchor(place), alone = fresh(chip(language), anchor) { $0.frame.width }
                for (model, name) in shapes {
                    let natural = fresh(model, anchor) { $0.frame.size }
                    for (earlier, start) in [(noticed(language), "a notice"), (typing(language), "rows and a footer")] {
                        let wide = fresh(earlier, anchor) { $0.frame.width }, what = "\(language), \(part) \(name), \(place), after \(start)"
                        expect(natural.width < wide - 20, "premise: \(what): it needs \(natural.width), it was \(wide)")
                        let panel = CandidatePanel()
                        panel.show(earlier, anchor: anchor)
                        for time in 1...2 {
                            panel.show(model, anchor: anchor)
                            shown(panel, NSSize(width: wide, height: natural.height), "\(what), time \(time)")
                        }
                        panel.show(chip(language), anchor: anchor)
                        panel.show(model, anchor: anchor)
                        shown(panel, NSSize(width: max(natural.width, alone), height: natural.height), "\(what), the chip alone in between")
                        away(panel)
                    }
                }
            }
        }

        static func drawn(_ language: String, _ name: String) {
            let look = NSAppearance(named: name == "dark" ? .darkAqua : .aqua), anchor = anchor("below")
            for target in targets {
                let alone = chip(language, into: target), what = "\(language), \(name), into \(target.code)", panel = CandidatePanel()
                panel.appearance = look
                panel.show(noticed(language, into: target), anchor: anchor)
                let before = Picture(panel.view)
                panel.show(alone, anchor: anchor)
                guard let frames = panel.view.chipFrames else { return expect(false, "\(what): no chip") }
                let picture = Picture(panel.view), first = fresh(alone, anchor, look) { Picture($0.view) }, room = CandidateView.Metrics.padding
                expect(panel.view.bounds.insetBy(dx: room - 0.5, dy: room - 0.5).contains(frames.whole), "\(what): the chip \(frames.whole) in \(panel.view.bounds)")
                expect(picture == first, "\(what): not the picture of a panel that shows the chip alone from the start")
                let ground = CandidateView(frame: panel.view.bounds)
                (ground.appearance, ground.drawsBackground) = (look, panel.view.drawsBackground)
                let empty = Picture(ground)
                guard empty.pixels.count == picture.pixels.count else { return expect(false, "\(what): the empty panel has another size") }
                let outside = picture.changed(from: empty, outside: frames.whole)
                expect(outside == 0, "\(what): \(outside) pixels outside the chip")
                expect(picture.part(frames.whole) == before.part(frames.whole), "\(what): the chip isn't drawn as beside the notice")
                for (part, frame) in [("source", frames.source), ("target", frames.target)] {
                    expect(Set(picture.part(frame.insetBy(dx: 6, dy: 3))).count > 8, "premise: \(what): no text in the \(part)")
                }
                away(panel)
            }
        }

        static func clicks(_ language: String, _ place: String) {
            let anchor = anchor(place)
            for target in targets {
                let panel = CandidatePanel(), view = panel.view, owner = Told(), what = "\(language), into \(target.code)"
                panel.take(by: owner, .init(select: nil, delete: nil, scroll: nil, chip: { [unowned owner] in owner.parts.append($0) }, handoff: nil))
                panel.show(noticed(language, into: target), anchor: anchor)
                panel.show(chip(language, into: target), anchor: anchor)
                guard let frames = view.chipFrames else { return expect(false, "\(what): no chip") }
                func click(_ point: NSPoint) -> [CandidateView.ChipPart] {
                    owner.parts = []
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { NSApp.sendEvent(event(type, view, at: point)) }
                    return owner.parts
                }
                for (part, frame) in [(CandidateView.ChipPart.source, frames.source), (.target, frames.target)] {
                    for x in [frame.minX + 1, frame.midX, frame.maxX - 1] {
                        let point = NSPoint(x: x, y: frame.midY), found = click(point)
                        expect(found == [part], "\(what): a click at \(point) on the \(part) finds \(found)")
                    }
                }
                let beside = click(NSPoint(x: frames.whole.maxX + 2, y: frames.whole.midY))
                expect(beside.isEmpty, "\(what): a click beside the chip finds \(beside)")
                away(panel)
            }
        }
    }
    """#
}
