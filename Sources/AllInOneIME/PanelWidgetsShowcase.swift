import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import CoreImage
import SwiftUI

/// `AllInOneIME --showcase OUT-DIR [dark] [zh] [backdrop=colorful|light|dark] [long|many|empty] [short] [scrolled]
/// [swipe=reminder|note] [site]`: the menu bar panel drawn with the self-test's sample data (`PanelStandIns`: this week's
/// sample, its times 12-hour in English and 24-hour in Chinese as the self-test's images are, whatever this Mac uses)
/// and two sample background commands; `long`: long titles and replies, to see what is cut; `many`: more reminders and
/// tasks than fit (the tasks' search field, "2 more…"); `empty`: nothing yet; `short`: on a screen whose visible part
/// is 600 pt tall (the panel capped below it: `FloatingPanel.maxPanelHeight`); `scrolled`: its cards scrolled to their
/// end under the header, which stays; `site`: the backdrop, without its slide's text, as wide as the website's picture of it (1520 × 900),
/// the panel whole in its middle. Drawn offscreen, so it needs no unlocked screen and shows nothing: over the
/// showcase's colorful backdrop (or a plain light or dark one), the glass being that backdrop blurred
/// (`FloatingPanelView.behind`), as the system blurs what's behind the window. Writes `panel.png`, then
/// `panel-swipe.png` with the first task (with `swipe=`, the first reminder or note) swiped open to its Remove button,
/// at twice the panel's size in points (a Retina screen's pixels). Nothing real is read or run.
@MainActor
enum PanelWidgetsShowcase {
    /// The backdrop around the panel.
    static let margin: CGFloat = 36
    /// `short`'s screen: its visible part's height.
    static let shortScreen: CGFloat = 600
    /// `scrolled`: the panel's cards drawn scrolled to their end.
    private static var scrolled = false
    /// `site`: the backdrop's width over its height, the website's picture's (1520 × 900), its text left out; nil: the margin all round.
    private static var siteAspect: CGFloat?

    enum Backdrop: String { case colorful, light, dark }

    static func run(output: URL, dark: Bool, chinese: Bool, options: [String]) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        UIText.choice = chinese ? "zh" : "en"
        UIText.clock24 = chinese
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let backdrop = options.lazy.compactMap { $0.hasPrefix("backdrop=") ? Backdrop(rawValue: String($0.dropFirst(9))) : nil }.first
            ?? .colorful
        let stand = PanelStandIns()
        stand.sample(chinese: chinese)
        let samples = PanelWidgetSamples(stand: stand, chinese: chinese)
        if options.contains("long") { samples.lengthen() }
        if options.contains("many") { samples.multiply() }
        if options.contains("empty") { samples.empty() }
        ScriptTasks.shared.showSamples(options.contains("empty") ? [] : samples.runs(long: options.contains("long")))
        let panel = FloatingPanel(sources: stand.sources)
        let screen = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875)
        if options.contains("short") {
            panel.visibleFrames = { [CGRect(x: screen.minX, y: screen.maxY - shortScreen, width: screen.width, height: shortScreen)] }
        }
        scrolled = options.contains("scrolled")
        siteAspect = options.contains("site") ? 1520 / 900 : nil
        panel.prepareWindow = { window in
            window.appearance = appearance
            window.alphaValue = 0  // it only holds the panel's state: the panel is drawn offscreen below
            window.ignoresMouseEvents = true
        }
        panel.checksOcclusion = false  // an invisible window never counts as seen
        panel.show(below: CGRect(x: screen.maxX - 200, y: screen.maxY, width: 22, height: 24))
        settle(1.5)
        draw(panel, over: backdrop, chinese: chinese, appearance: appearance, to: output, name: "panel")
        if let row = rowToSwipe(in: panel, options: options) {
            panel.showSwiped(row)
            settle(0.3)
            draw(panel, over: backdrop, chinese: chinese, appearance: appearance, to: output, name: "panel-swipe")
        }
        panel.closeDropDown()
        exit(0)
    }

    /// The first task, or with `swipe=reminder` or `swipe=note` the first of those.
    private static func rowToSwipe(in panel: FloatingPanel, options: [String]) -> PanelRow? {
        switch options.first(where: { $0.hasPrefix("swipe=") }).map({ String($0.dropFirst(6)) }) {
        case "reminder":
            if case let .list(items) = panel.reminders, let item = items.first { return .reminder(item.id) }
        case "note":
            return panel.notes.first.map { .note($0.id) }
        default:
            if case let .list(rows) = panel.tasks, let row = rows.first { return .task(row.id) }
        }
        return nil
    }

    /// The panel over the backdrop, its glass the backdrop blurred, at 2×.
    private static func draw(_ panel: FloatingPanel, over backdrop: Backdrop, chinese: Bool, appearance: NSAppearance?,
                             to output: URL, name: String) {
        let panelSize = CGSize(width: FloatingPanel.width, height: ceil(panel.height))
        var size = CGSize(width: panelSize.width + 2 * margin, height: panelSize.height + 2 * margin)
        if let aspect = siteAspect { size.width = max(size.width, (size.height * aspect).rounded()) }
        let origin = CGPoint(x: ((size.width - panelSize.width) / 2).rounded(), y: margin)
        guard let back = bitmap(BackdropView(kind: backdrop, chinese: chinese, showsText: siteAspect == nil), size: size, scale: 2, appearance: appearance),
              let blurred = blur(back, size: size) else { return print("  could not draw the backdrop") }
        let backImage = NSImage(size: size)
        backImage.addRepresentation(back)
        FloatingPanelView.behind = (blurred, origin)
        defer { FloatingPanelView.behind = nil }
        let scene = ZStack(alignment: .topLeading) {
            Image(nsImage: backImage)
            FloatingPanelView(panel: panel)
                .frame(width: panelSize.width, height: panelSize.height)
                .shadow(color: .black.opacity(0.3), radius: 18, y: 8)  // the window's
                .offset(x: origin.x, y: origin.y)
        }
        let url = output.appendingPathComponent("\(name).png")
        guard let png = bitmap(scene, size: size, scale: 2, appearance: appearance, scrolled: scrolled)?
                .representation(using: .png, properties: [:]),
              (try? png.write(to: url)) != nil else { return print("  could not write \(url.path)") }
        print("  \(url.path) (\(Int(size.width * 2))×\(Int(size.height * 2)))")
    }

    /// `view` drawn offscreen in `appearance`, `scale` pixels a point; `scrolled`: what scrolls in it, at its end.
    private static func bitmap<V: View>(_ view: V, size: CGSize, scale: CGFloat, appearance: NSAppearance?,
                                        scrolled: Bool = false) -> NSBitmapImageRep? {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = appearance
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        settle(0.6)
        if scrolled { scrollToEnd(host) }
        defer { window.close() }
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }

    /// Each scroll view in `view` that has more than it shows, scrolled to its end, and drawn so.
    private static func scrollToEnd(_ view: NSView) {
        func scrolls(_ view: NSView) -> [NSScrollView] {
            if let scroll = view as? NSScrollView { return [scroll] }
            return view.subviews.flatMap(scrolls)
        }
        for scroll in scrolls(view) {
            guard let document = scroll.documentView, document.frame.height > scroll.contentView.bounds.height else { continue }
            let clip = scroll.contentView
            clip.scroll(to: NSPoint(x: clip.bounds.minX, y: document.isFlipped ? document.frame.height - clip.bounds.height : 0))
            scroll.reflectScrolledClipView(clip)
        }
        settle(0.3)
    }

    /// The backdrop as the system's glass shows it: blurred, a little more colorful.
    private static func blur(_ rep: NSBitmapImageRep, size: CGSize) -> NSImage? {
        guard let input = CIImage(bitmapImageRep: rep) else { return nil }
        let blurred = input.clampedToExtent().applyingGaussianBlur(sigma: 30).cropped(to: input.extent)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.3])
        guard let image = CIContext().createCGImage(blurred, from: input.extent) else { return nil }
        return NSImage(cgImage: image, size: size)
    }

    /// The main run loop, for `seconds`: what the panel reads (stand-ins, on the main actor) comes in meanwhile.
    private static func settle(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    /// A busy, colorful screen, as the showcase's (the glass blurs it), or a plain light or dark one.
    private struct BackdropView: View {
        let kind: Backdrop
        let chinese: Bool
        /// Off for `site`: the wide backdrop shows its slide's edges beside the panel, and cut-off text looks broken.
        let showsText: Bool

        var body: some View {
            switch kind {
            case .light: Color(white: 0.95)
            case .dark: Color(white: 0.11)
            case .colorful:
                ZStack {
                    LinearGradient(colors: [Color(red: 0.98, green: 0.6, blue: 0.3), Color(red: 0.92, green: 0.3, blue: 0.45),
                                            Color(red: 0.6, green: 0.3, blue: 0.9), Color(red: 0.25, green: 0.55, blue: 0.95)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    if showsText { slide }
                }
            }
        }

        private var slide: some View {
            VStack(alignment: .leading, spacing: 18) {
                Text(chinese ? "第四季度计划" : "Q4 Planning").font(.system(size: 52, weight: .heavy))
                ForEach(chinese ? ["上线新手引导", "改版价格页", "招两位工程师", "用户访谈", "进入欧洲市场", "年终总结"]
                                : ["Ship the onboarding flow", "Review the pricing page", "Hire two engineers",
                                   "Customer interviews", "Launch in Europe", "Year in review"], id: \.self) {
                    Text("• " + $0).font(.system(size: 30, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(48)
        }
    }
}

/// The stand-ins' data made long, many or empty, and two background commands: samples, never the user's.
@MainActor
struct PanelWidgetSamples {
    let stand: PanelStandIns
    let chinese: Bool

    /// Long titles and replies, to see what's cut.
    func lengthen() {
        let titles = chinese ? ["给物业打电话确认下周二上午维修热水器的具体时间", "把第四季度预算表发给财务部门的王经理审核"]
            : ["Call the building office about Tuesday morning's water heater repair", "Send the Q4 budget sheet to finance for review"]
        stand.reminders = zip(stand.reminders, titles).map {
            RemindersBridge.Reminder(id: $0.id, title: $1, due: $0.due, hasTime: $0.hasTime, overdue: $0.overdue)
        }
        let names = chinese ? ["重构登录模块并把所有旧的会话接口迁移到新的认证服务", "为支付流程补齐单元测试和集成测试"]
            : ["Refactor the login module and move every old session API to the new auth service",
               "Write unit and integration tests for the whole checkout flow"]
        stand.sessions = stand.sessions.map { sessions in
            zip(sessions, names).map { session, name in
                var session = session
                session.name = name
                return session
            }
        }
        stand.replies = stand.replies.mapValues {
            $0 + (chinese ? "，接下来还要检查所有调用方并更新文档" : ", then every caller is checked and the docs are updated")
        }
        var notes = SavedNotes()
        notes.add(id: "x-coredata://sample/p2", title: chinese ? "周末去超市要买的东西：牛奶、鸡蛋、面包和水果" : "Weekend shopping: milk, eggs, bread and fruit",
                  at: stand.now - 3 * 3600)
        notes.add(id: "x-coredata://sample/p1", title: chinese ? "第四季度产品路线图评审会议的要点和每项待办的负责人"
                  : "Q4 product roadmap review: key points and who owns each action item", at: stand.now - 10 * 60)
        SavedNotesStore.save(notes, to: stand.defaults)
    }

    /// More reminders and tasks than are shown at once.
    func multiply() {
        let base = stand.reminders
        stand.reminders = base + (1...8).map { index in
            RemindersBridge.Reminder(id: "more\(index)", title: chinese ? "待办事项 \(index)" : "To-do \(index)", due: nil, hasTime: false,
                                     overdue: false)
        }
        let ms = stand.now.timeIntervalSince1970 * 1000
        stand.sessions = (stand.sessions ?? []) + (1...5).map { index in
            AgentSession(id: "more\(index)", sessionId: "more\(index)", name: chinese ? "后台任务 \(index)" : "Background task \(index)",
                         state: "done", startedAt: ms - Double(index + 3) * 3_600_000)
        }
    }

    /// Nothing saved, added, started or counted yet.
    func empty() {
        stand.reminders = []
        stand.sessions = []
        stand.week = nil
        SavedNotesStore.save(SavedNotes(), to: stand.defaults)
    }

    /// One done an hour ago and one running for three minutes, oldest first.
    func runs(long: Bool) -> [ScriptTasks.Run] {
        func command(_ name: String, _ title: String) -> ScriptCommand {
            ScriptCommand(file: URL(fileURLWithPath: "/sample/\(name).sh"), name: name, title: title)
        }
        let resize = long ? (chinese ? "把桌面上所有截图压缩成适合发邮件的小尺寸并归档" : "Shrink every screenshot on the Desktop for email and archive them")
            : (chinese ? "压缩图片" : "Resize images")
        return [
            ScriptTasks.Run(id: 1, command: command("export", chinese ? "导出 PDF" : "Export to PDF"), started: stand.now - 3600,
                            finished: stand.now - 3540, outcome: .done,
                            output: .parse(chinese ? "已保存 3 页到「下载」" : "Saved 3 pages to Downloads"), detached: true),
            ScriptTasks.Run(id: 2, command: command("resize", resize), started: stand.now - 180, detached: true),
        ]
    }
}
