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

    @Test(arguments: [("fromPrivacy", "more"), ("fromAgent", "commands")])
    func aClickOnTheRowOfAnOpenGroupGoesBackToItsPage(_ step: String, _ page: String) throws {
        let report = try Self.told.get()
        #expect(report["\(step).picked"] == page, "\(report)")
    }

    @Test(arguments: [("commonToMore", "more"), ("commonToAI", "ai"), ("privacyToAI", "ai")])
    func aClickOnAnotherRowOpensItOnce(_ step: String, _ page: String) throws {
        let report = try Self.told.get()
        #expect(report["\(step).picked"] == page, "\(report)")
    }

    @Test func aClickOnTheOpenRowPicksNothingAndTheNextClickStillWorks() throws {
        let report = try Self.told.get()
        #expect(report["moreToMore.picked"] == "", "\(report)")
        #expect(report["afterMoreToMore.picked"] == "ai", "\(report)")
    }

    @Test(arguments: [("openCommonToMore", "more"), ("openPrivacyToMore", "more"), ("openCommonToAI", "ai"), ("openPrivacyToAI", "ai")])
    func oneClickOnARowWhileThePopoverIsOpenOpensItsPageAndClosesThePopover(_ step: String, _ page: String) throws {
        let report = try Self.told.get()
        #expect(report["\(step).before.shown"] == "true", "\(report)")
        #expect(report["\(step).picked"] == page, "\(report)")
        #expect(report["\(step).after.shown"] == "false", "\(report)")
    }

    @Test func thePopoverClosesWhenThePointerLeaves() throws {
        let report = try Self.told.get()
        #expect(report["stay.shown"] == "true", "\(report)")
        #expect(report["left.shown"] == "false", "\(report)")
        #expect(report["left.picked"] == "", "\(report)")
    }

    @Test func nothingIsVisibleOnTheScreen() throws {
        let report = try Self.told.get()
        #expect(report["visibleWindows"] == "0", "\(report)")
    }

    static let childSource = #"""

        Platform.current.secrets = .inMemory()
        MainActor.assumeIsolated { SettingsModel.looksUpKeys = false }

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

            static func actAsTheActiveApp() {
                guard let method = class_getInstanceMethod(NSApplication.self, #selector(getter: NSApplication.isActive)) else { return }
                let active: @convention(block) (AnyObject) -> Bool = { _ in true }
                method_setImplementation(method, imp_implementationWithBlock(active))
            }

            static func keepWindowsInvisible() {
                typealias SetAlpha = @convention(c) (AnyObject, Selector, CGFloat) -> Void
                typealias Order = @convention(c) (AnyObject, Selector, Int, Int) -> Void
                let setAlpha = #selector(setter: NSWindow.alphaValue), order = #selector(NSWindow.order(_:relativeTo:))
                guard let alphaMethod = class_getInstanceMethod(NSWindow.self, setAlpha),
                      let orderMethod = class_getInstanceMethod(NSWindow.self, order) else { return }
                let originalAlpha = unsafeBitCast(method_getImplementation(alphaMethod), to: SetAlpha.self)
                let originalOrder = unsafeBitCast(method_getImplementation(orderMethod), to: Order.self)
                let invisible: @convention(block) (AnyObject, CGFloat) -> Void = { window, _ in originalAlpha(window, setAlpha, 0) }
                let orderedInvisible: @convention(block) (AnyObject, Int, Int) -> Void = { window, mode, other in
                    originalAlpha(window, setAlpha, 0)
                    originalOrder(window, order, mode, other)
                }
                method_setImplementation(alphaMethod, imp_implementationWithBlock(invisible))
                method_setImplementation(orderMethod, imp_implementationWithBlock(orderedInvisible))
            }

            static var visibleWindows = 0

            static func countVisibleWindows() {
                let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
                visibleWindows += all.filter {
                    $0[kCGWindowOwnerPID as String] as? Int32 == getpid() && ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0
                }.count
            }

            static func awayFromThePointer(_ window: NSWindow) {
                guard let screen = NSScreen.main?.visibleFrame else { return }
                let left = NSEvent.mouseLocation.x > screen.midX
                window.setFrameOrigin(NSPoint(x: left ? screen.minX + 40 : screen.maxX - window.frame.width - 340, y: screen.midY - 200))
            }

            static func press(_ row: SettingsPage, _ window: NSWindow) -> Bool {
                guard let table = window.contentView.flatMap({ first(NSTableView.self, in: $0) }),
                      let place = SettingsPage.sidebar.firstIndex(of: row), let divider = SettingsPage.sidebar.firstIndex(of: .more)
                else { return false }
                let frame = table.convert(table.rect(ofRow: place < divider ? place : place + 1), to: nil)
                let point = NSPoint(x: frame.midX, y: frame.midY)
                guard let down = mouse(.leftMouseDown, window, point), let up = mouse(.leftMouseUp, window, point) else { return false }
                NSApp.postEvent(down, atStart: false)
                NSApp.postEvent(up, atStart: false)
                let end = Date().addingTimeInterval(3)
                while Date() < end,
                      let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.3), inMode: .default, dequeue: true) {
                    NSApp.sendEvent(next)
                }
                pump(1)
                return true
            }

            static func click(_ step: String, on row: SettingsPage, from page: SettingsPage, _ state: MoreGroupsPage, _ window: NSWindow,
                              pointing hover: HoverOpening? = nil) {
                state.page = page
                pump(1)
                hover?.pointer(over: .icon, true)
                if hover != nil { pump(1.5) }
                window.makeKey()
                pump(0.1)
                state.picked = []
                tell("\(step).before")
                countVisibleWindows()
                let pressed = press(row, window)
                emit("\(step).picked", pressed ? state.picked.map(\.rawValue).joined(separator: ",") : "no row")
                tell("\(step).after")
            }

            static func run() {
                UIText.choice = "en"
                let app = NSApplication.shared
                app.setActivationPolicy(.accessory)
                app.finishLaunching()
                actAsTheActiveApp()
                keepWindowsInvisible()
                _ = app.perform(Selector(("accessibilitySetValue:forAttribute:")), with: true as NSNumber, with: "AXEnhancedUserInterface")
                let state = MoreGroupsPage(), hover = HoverOpening()
                let window = NSWindow(contentViewController: NSHostingController(rootView: MoreGroupsHost(state: state, hover: hover)))
                window.isReleasedWhenClosed = false
                window.alphaValue = 0
                window.setContentSize(NSSize(width: 230, height: 400))
                awayFromThePointer(window)
                window.orderFrontRegardless()
                pump(1)
                tell("before")
                emit("groups", SettingsPage.groups.map(\.title).joined(separator: "\n"))

                hover.pointer(over: .icon, true)
                pump(1.5)
                tell("hovered")
                countVisibleWindows()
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

                click("warmUp", on: .common, from: .common, state, window)
                click("fromPrivacy", on: .more, from: .privacy, state, window)
                click("fromAgent", on: .commands, from: .agent, state, window)
                click("commonToMore", on: .more, from: .common, state, window)
                click("commonToAI", on: .ai, from: .common, state, window)
                click("privacyToAI", on: .ai, from: .privacy, state, window)
                click("moreToMore", on: .more, from: .more, state, window)
                click("afterMoreToMore", on: .ai, from: .more, state, window)

                click("openCommonToMore", on: .more, from: .common, state, window, pointing: hover)
                click("openPrivacyToMore", on: .more, from: .privacy, state, window, pointing: hover)
                click("openCommonToAI", on: .ai, from: .common, state, window, pointing: hover)
                click("openPrivacyToAI", on: .ai, from: .privacy, state, window, pointing: hover)

                state.page = .common
                pump(1)
                state.picked = []
                hover.pointer(over: .icon, true)
                pump(1.5)
                tell("stay")
                hover.pointer(over: .icon, false)
                pump(1.5)
                tell("left")
                emit("left.picked", state.picked.map(\.rawValue).joined(separator: ","))
                emit("visibleWindows", "\(visibleWindows)")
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
