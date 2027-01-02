import AllInOneIMECore
import AppKit

@MainActor
final class MenuBarIcon {
    static let shared = MenuBarIcon()

    private var item: NSStatusItem?
    private(set) var translating = false
    private(set) var code: String?
    private(set) var hasNews = false
    private var newDot: MenuBarNewDot?

    func apply(_ on: Bool) {
        if on, item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            if let button = item.button {
                button.target = self
                button.action = #selector(clicked(_:))
            }
            self.item = item
            update()
            log.notice("menu bar icon shown")
        } else if !on, let item {
            FloatingPanel.shared.closeDropDown()
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
            log.notice("menu bar icon removed")
        }
    }

    func setTranslating(_ on: Bool) {
        guard on != translating else { return }
        translating = on
        update()
    }

    func setCode(_ name: String?) {
        guard name != code else { return }
        code = name
        update()
    }

    func setHasNews(_ on: Bool) {
        guard on != hasNews else { return }
        hasNews = on
        update()
    }

    private func update() {
        guard let button = item?.button else { return }
        let mark = Bundle.main.image(forResource: "panel-icon")
            ?? NSImage(systemSymbolName: "infinity", accessibilityDescription: nil)
        let drawn = code != nil ? mark.map(Self.coded) : translating ? mark.map(Self.badged) : mark
        let image = hasNews ? drawn.map(MenuBarNewDot.cleared) : drawn
        image?.isTemplate = true
        image?.accessibilityDescription = code.map { "AllInOneIME: " + $0 }
            ?? (translating ? tr("AllInOneIME：边打边译 已开启", "AllInOneIME: Translate as You Type on") : "AllInOneIME")
        button.image = image
        button.toolTip = tr("AllInOneIME：笔记、提醒、Claude 任务", "AllInOneIME: notes, reminders, Claude tasks")
            + (translating ? tr(" · 边打边译 已开启", " · Translate as You Type on") : "")
            + (code.map { " · " + $0 } ?? "")
        if hasNews { showNews(on: button, image) } else { hideNews() }
    }

    private func showNews(on button: NSStatusBarButton, _ image: NSImage?) {
        image?.accessibilityDescription = NewMark.spoken(image?.accessibilityDescription ?? "AllInOneIME", true)
        button.toolTip = (button.toolTip ?? "") + " · " + NewMark.words
        guard newDot?.superview !== button else { return }
        let dot = MenuBarNewDot(frame: button.bounds)
        dot.autoresizingMask = [.width, .height]
        button.addSubview(dot)
        newDot = dot
    }

    private func hideNews() {
        newDot?.removeFromSuperview()
        newDot = nil
    }

    private static func coded(_ mark: NSImage) -> NSImage {
        NSImage(size: mark.size, flipped: false) { rect in
            mark.draw(in: rect)
            let side = rect.width * 0.55
            let corner = NSRect(x: rect.maxX - side, y: rect.minY, width: side, height: side * 0.8)
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(roundedRect: corner.insetBy(dx: -1, dy: -1), xRadius: 2, yRadius: 2).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            let font = NSFont.monospacedSystemFont(ofSize: corner.height * 0.95, weight: .heavy)
            let text = NSAttributedString(string: "{}", attributes: [.font: font, .foregroundColor: NSColor.black])
            let size = text.size()
            text.draw(at: NSPoint(x: corner.midX - size.width / 2, y: corner.midY - size.height / 2))
            return true
        }
    }

    private static func badged(_ mark: NSImage) -> NSImage {
        NSImage(size: mark.size, flipped: false) { rect in
            mark.draw(in: rect)
            let side = rect.width * 0.36
            let dot = NSRect(x: rect.maxX - side, y: rect.minY, width: side, height: side)
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: dot.insetBy(dx: -1.5, dy: -1.5)).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            NSColor.black.setFill()
            NSBezierPath(ovalIn: dot).fill()
            return true
        }
    }

    func owns(_ event: NSEvent) -> Bool {
        guard let window = item?.button?.window else { return false }
        return event.window === window
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        guard let window = sender.window else { return }
        FloatingPanel.shared.toggleDropDown(below: window.convertToScreen(sender.convert(sender.bounds, to: nil)))
    }
}
