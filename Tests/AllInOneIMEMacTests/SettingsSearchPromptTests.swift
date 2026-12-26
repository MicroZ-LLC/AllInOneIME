import Foundation
import Testing

struct SettingsSearchPromptTests {
    private static let told: Result<[String: String], Error> = Result {
        let executable = try MagicKeyOnlyOneChild.compile(childSource, name: "settings-search-prompt")
        let result = try ReviewUI076Process.run(executable, [], repository: MagicKeyOnlyOneChild.repository, timeout: 120)
        guard result.status == 0 else {
            throw MagicKeyOnlyOneChild.Failure(description: "the child failed (\(result.status)):\n\(result.output.suffix(4000))")
        }
        return ReviewUI076Process.values(result.output)
    }

    static let looks = ["en.light", "en.dark", "zh.light", "zh.dark"]

    private static func ink(_ look: String, _ step: String, _ report: [String: String]) throws -> Double {
        try #require(report["\(look).\(step).ink"].flatMap(Double.init), "\(look).\(step): \(report)")
    }

    private static func showsPrompt(_ look: String, _ step: String, _ report: [String: String]) throws -> Bool {
        abs(try ink(look, step, report) - ink(look, "empty", report)) <= 3
    }

    private static func showsOnlyLetters(_ look: String, _ step: String, _ report: [String: String]) throws -> Bool {
        let drawn = try ink(look, step, report)
        return try drawn > 4 && drawn < ink(look, "empty", report) * 0.65
    }

    @Test(arguments: looks)
    func theEmptyFieldShowsThePrompt(_ look: String) throws {
        let report = try Self.told.get()
        #expect(try Self.ink(look, "empty", report) > 50, "\(report)")
        #expect(try Self.showsPrompt(look, "focused", report), "\(report)")
        #expect(report["\(look).dark"] == "\(look.hasSuffix("dark"))", "\(report)")
    }

    @Test(arguments: looks, ["composingShort", "composing"])
    func thePromptIsNotDrawnOverTheLettersBeingComposed(_ look: String, _ step: String) throws {
        let report = try Self.told.get()
        #expect(report["\(look).\(step).marked"] == "true", "\(report)")
        #expect(try Self.showsOnlyLetters(look, step, report), "\(report)")
    }

    @Test(arguments: looks)
    func thePromptIsBackWhenTheComposedLettersAreDeleted(_ look: String) throws {
        let report = try Self.told.get()
        #expect(report["\(look).composingDeleted.marked"] == "false", "\(report)")
        #expect(report["\(look).composingDeleted.query"] == "", "\(report)")
        #expect(try Self.showsPrompt(look, "composingDeleted", report), "\(report)")
    }

    @Test(arguments: looks, [("committed", "你好"), ("typed", "nihao")])
    func committedTextIsSearchedForWithoutThePrompt(_ look: String, _ step: (name: String, query: String)) throws {
        let report = try Self.told.get()
        #expect(report["\(look).\(step.name).query"] == step.query, "\(report)")
        #expect(report["\(look).\(step.name).marked"] == "false", "\(report)")
        #expect(try Self.showsOnlyLetters(look, step.name, report), "\(report)")
    }

    @Test(arguments: looks, ["committedDeleted", "queryCleared"])
    func thePromptIsBackWhenTheTextIsGone(_ look: String, _ step: String) throws {
        let report = try Self.told.get()
        #expect(report["\(look).\(step).query"] == "", "\(report)")
        #expect(report["\(look).\(step).text"] == "", "\(report)")
        #expect(try Self.showsPrompt(look, step, report), "\(report)")
    }

    static let childSource = #"""

        Platform.current.secrets = .inMemory()
        MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

        @MainActor
        struct SearchPromptField {
            let look: String
            let window: NSWindow
            let field: NSTextField
            let sidebar: SettingsSidebarModel

            func tell(_ step: String) {
                SearchPromptChild.pump(0.4)
                let editor = field.currentEditor() as? NSTextView
                SearchPromptChild.emit("\(look).\(step).ink", "\(ink())")
                SearchPromptChild.emit("\(look).\(step).query", sidebar.query)
                SearchPromptChild.emit("\(look).\(step).text", editor?.string ?? field.stringValue)
                SearchPromptChild.emit("\(look).\(step).marked", "\(editor?.hasMarkedText() ?? false)")
            }

            private func ink() -> Double {
                guard let frame = window.contentView?.superview else { return -1 }
                let area = field.convert(field.bounds, to: frame)
                guard let image = frame.bitmapImageRepForCachingDisplay(in: area) else { return -2 }
                frame.cacheDisplay(in: area, to: image)
                let columns = (0..<image.pixelsWide).filter { x in
                    (0..<image.pixelsHigh).contains { y in differs(parts(image, x, y), parts(image, image.pixelsWide - 1, y)) }
                }
                guard let left = columns.first, let right = columns.last else { return 0 }
                return Double(right - left + 1) * area.width / Double(image.pixelsWide)
            }

            private func parts(_ image: NSBitmapImageRep, _ x: Int, _ y: Int) -> [CGFloat] {
                guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return [0, 0, 0, 0] }
                let alpha = color.alphaComponent
                return [color.redComponent * alpha, color.greenComponent * alpha, color.blueComponent * alpha, alpha]
            }

            private func differs(_ one: [CGFloat], _ other: [CGFloat]) -> Bool {
                zip(one, other).contains { abs($0 - $1) > 0.15 }
            }
        }

        @MainActor
        enum SearchPromptChild {
            static let nowhere = NSRange(location: NSNotFound, length: 0)

            static func emit(_ key: String, _ value: String) {
                print("KV\t\(key)\t" + Data(value.utf8).base64EncodedString())
                fflush(stdout)
            }

            static func pump(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

            static func all<V: NSView>(_ type: V.Type, in view: NSView) -> [V] {
                ((view as? V).map { [$0] } ?? []) + view.subviews.flatMap { all(type, in: $0) }
            }

            static func compose(_ letters: String, in editor: NSTextView) {
                editor.setMarkedText(letters, selectedRange: NSRange(location: letters.utf16.count, length: 0), replacementRange: nowhere)
            }

            static func check(_ language: String, dark: Bool) {
                UIText.choice = language
                let look = "\(language).\(dark ? "dark" : "light")"
                let config = FileManager.default.temporaryDirectory.appendingPathComponent("prompt-\(UUID().uuidString).json")
                let sidebar = SettingsSidebarModel(defaults: nil)
                let window = SettingsWindow.makeWindow(SettingsModel(configURL: config, persists: false), page: .common, sidebar: sidebar)
                window.alphaValue = 0
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                window.setContentSize(NSSize(width: 880, height: 700))
                window.orderFrontRegardless()
                window.makeKey()
                pump(1)
                defer { window.close() }
                guard let split = window.contentView.flatMap({ all(NSSplitView.self, in: $0).first }),
                      let field = split.arrangedSubviews.first.flatMap({ all(NSTextField.self, in: $0).first(where: \.isEditable) })
                else { return emit("\(look).missing", "no search field") }
                emit("\(look).dark", "\(field.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)")
                let search = SearchPromptField(look: look, window: window, field: field, sidebar: sidebar)
                window.makeFirstResponder(nil)
                search.tell("empty")
                window.makeFirstResponder(field)
                pump(0.4)
                guard let editor = field.currentEditor() as? NSTextView else { return emit("\(look).missing", "no editor") }
                search.tell("focused")

                compose("ni", in: editor)
                search.tell("composingShort")
                compose("nihao", in: editor)
                search.tell("composing")
                compose("", in: editor)
                search.tell("composingDeleted")

                compose("nihao", in: editor)
                pump(0.4)
                editor.insertText("你好", replacementRange: nowhere)
                search.tell("committed")
                editor.selectAll(nil)
                editor.deleteBackward(nil)
                search.tell("committedDeleted")

                editor.insertText("nihao", replacementRange: nowhere)
                search.tell("typed")
                sidebar.query = ""
                search.tell("queryCleared")
            }

            static func run() {
                let app = NSApplication.shared
                app.setActivationPolicy(.accessory)
                app.finishLaunching()
                for language in ["en", "zh"] {
                    check(language, dark: false)
                    check(language, dark: true)
                }
            }
        }

        MainActor.assumeIsolated {
            SearchPromptChild.run()
            fflush(stdout)
            _exit(0)
        }
        """#
}
