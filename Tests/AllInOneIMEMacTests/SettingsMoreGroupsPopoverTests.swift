import Foundation
import Testing

struct SettingsMoreGroupsPopoverTests {
    private static let told: Result<[String: String], Error> = Result {
        let executable = try MagicKeyOnlyOneChild.compile(childSource, name: "settings-more-groups")
        let result = try ReviewUI076Process.run(executable, [], repository: MagicKeyOnlyOneChild.repository, timeout: 120)
        guard result.status == 0 else {
            throw MagicKeyOnlyOneChild.Failure(description: "the child failed (\(result.status)):\n\(result.output.suffix(4000))")
        }
        return ReviewUI076Process.values(result.output)
    }

    @Test func thePointerOnMoreSettingsShowsItsGroups() throws {
        let report = try Self.told.get()
        #expect(report["before.shown"] == "false", "\(report)")
        #expect(report["hovered.shown"] == "true", "\(report)")
        #expect(report["hovered.groups"] == report["groups"], "\(report)")
    }

    @Test func aClickOnAGroupOpensItAndClosesThePopover() throws {
        let report = try Self.told.get()
        #expect(report["clicked.picked"] == "privacy", "\(report)")
        #expect(report["clicked.shown"] == "false", "\(report)")
    }

    @Test func anotherPageClosesThePopover() throws {
        let report = try Self.told.get()
        #expect(report["hoveredAgain.shown"] == "true", "\(report)")
        #expect(report["pageChanged.shown"] == "false", "\(report)")
    }

    @Test func aClickOnTheRowOfAnOpenGroupGoesBackToItsPage() throws {
        let report = try Self.told.get()
        #expect(report["fromPrivacy.picked"] == "more", "\(report)")
        #expect(report["fromAgent.picked"] == "commands", "\(report)")
    }

    @Test func aClickOnAnotherRowOpensItOnce() throws {
        let report = try Self.told.get()
        #expect(report["fromCommon.picked"] == "more", "\(report)")
        #expect(report["fromMore.picked"] == "", "\(report)")
    }

    static let childSource = #"""

        Platform.current.secrets = .inMemory()

        @MainActor
        final class MoreGroupsPage: ObservableObject {
            @Published var page = SettingsPage.common
            var picked: [SettingsPage] = []
        }

        struct MoreGroupsHost: View {
            @ObservedObject var state: MoreGroupsPage
            let hover: HoverOpening

            var body: some View {
                SettingsSidebarList(page: state.page, config: .default, issues: [], updates: 0, full: true, pick: {
                    state.picked.append($0)
                    state.page = $0
                }, hover: hover)
            }
        }

        @MainActor
        enum MoreGroupsChild {
            static func emit(_ key: String, _ value: String) {
                print("KV\t\(key)\t" + Data(value.utf8).base64EncodedString())
                fflush(stdout)
            }

            static func pump(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

            static var popover: NSWindow? { NSApp.windows.first { $0.isVisible && $0.className.contains("Popover") } }

            static func ax(_ node: NSObject, _ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }

            static func buttons(_ root: NSObject, _ depth: Int = 0) -> [NSObject] {
                guard depth < 40 else { return [] }
                let own = ax(root, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue ? [root] : []
                return own + ((ax(root, "accessibilityChildren") as? [NSObject]) ?? []).flatMap { buttons($0, depth + 1) }
            }

            static func label(_ node: NSObject) -> String { ax(node, "accessibilityLabel") as? String ?? "" }

            static func tell(_ step: String) { emit("\(step).shown", "\(popover != nil)") }

            static func first<V: NSView>(_ type: V.Type, in root: NSView) -> V? {
                root as? V ?? root.subviews.lazy.compactMap { first(type, in: $0) }.first
            }

            static func mouse(_ type: NSEvent.EventType, _ window: NSWindow, _ point: NSPoint) -> NSEvent? {
                NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                                   pressure: type == .leftMouseDown ? 1 : 0)
            }

            static func click(_ step: String, on row: SettingsPage, from page: SettingsPage, _ state: MoreGroupsPage, _ window: NSWindow) {
                state.page = page
                pump(1)
                state.picked = []
                guard let table = window.contentView.flatMap({ first(NSTableView.self, in: $0) }),
                      let place = SettingsPage.sidebar.firstIndex(of: row), let divider = SettingsPage.sidebar.firstIndex(of: .more)
                else { return emit("\(step).picked", "no row") }
                let frame = table.convert(table.rect(ofRow: place < divider ? place : place + 1), to: nil)
                let point = NSPoint(x: frame.midX, y: frame.midY)
                guard let down = mouse(.leftMouseDown, window, point), let up = mouse(.leftMouseUp, window, point) else { return }
                NSApp.postEvent(up, atStart: false)
                window.sendEvent(down)
                while let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.3), inMode: .default, dequeue: true) {
                    NSApp.sendEvent(next)
                }
                pump(0.5)
                emit("\(step).picked", state.picked.map(\.rawValue).joined(separator: ","))
            }

            static func run() {
                UIText.choice = "en"
                let app = NSApplication.shared
                app.setActivationPolicy(.accessory)
                app.finishLaunching()
                _ = app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
                let state = MoreGroupsPage(), hover = HoverOpening()
                let window = NSWindow(contentViewController: NSHostingController(rootView: MoreGroupsHost(state: state, hover: hover)))
                window.isReleasedWhenClosed = false
                window.alphaValue = 0
                window.setContentSize(NSSize(width: 230, height: 400))
                window.orderFrontRegardless()
                pump(1)
                tell("before")
                emit("groups", SettingsPage.groups.map(\.title).joined(separator: "\n"))

                hover.pointer(over: .icon, true)
                pump(1.5)
                tell("hovered")
                let found = popover?.contentView.map { buttons($0) } ?? []
                emit("hovered.groups", found.map(label).joined(separator: "\n"))
                let press = NSSelectorFromString("accessibilityPerformPress")
                if let privacy = found.first(where: { label($0) == SettingsPage.privacy.title }), privacy.responds(to: press) { _ = privacy.perform(press) }
                pump(1.5)
                emit("clicked.picked", state.picked.map(\.rawValue).joined(separator: ","))
                tell("clicked")

                hover.pointer(over: .icon, true)
                pump(1.5)
                tell("hoveredAgain")
                state.page = .ai
                pump(1.5)
                tell("pageChanged")

                click("fromPrivacy", on: .more, from: .privacy, state, window)
                click("fromAgent", on: .commands, from: .agent, state, window)
                click("fromCommon", on: .more, from: .common, state, window)
                click("fromMore", on: .more, from: .more, state, window)
                window.close()
            }
        }

        MainActor.assumeIsolated {
            MoreGroupsChild.run()
            fflush(stdout)
            _exit(0)
        }
        """#
}
