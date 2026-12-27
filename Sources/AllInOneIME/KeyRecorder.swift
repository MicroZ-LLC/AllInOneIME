import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct KeyRecorder: View {
    @Binding var key: ActionKey
    @State private var recording = false
    @State private var refused = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Text(recording ? (refused ? tr("要带 ⌃、⌥ 或 ⌘", "Add ⌃, ⌥ or ⌘") : tr("按下新的键", "Type the key")) : UIText.pickerName(key))
                .foregroundStyle(recording ? Color.accentColor : .primary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(recording ? Color.accentColor.opacity(0.12) : .clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(recording ? Color.accentColor : .clear, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -6)
        .help(tr("点一下，再按新的键", "Click, then press the new key"))
        .accessibilityLabel(tr("执行键：", "Action key: ") + UIText.pickerName(key))
        .accessibilityHint(tr("点一下录制新的键", "Click to record another key"))
        .contextMenu {
            if key != .enter { Button(tr("恢复 ⏎", "Use ⏎")) { key = .enter } }
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        refused = false
        var optionDown = false
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            if event.type == .flagsChanged {
                let flags = event.modifierFlags.intersection([.shift, .control, .option, .command])
                if flags == .option {
                    optionDown = true
                } else if flags.isEmpty, optionDown {
                    finish(.optionTap)
                } else {
                    optionDown = false
                }
                return event
            }
            optionDown = false
            if event.keyCode == VirtualKey.escape, event.modifierFlags.intersection([.control, .option, .command]).isEmpty {
                stop()
                return nil
            }
            let modifiers = AllInOneIMEInputController.modifiers(event.modifierFlags)
            if let recorded = ActionKey.recorded(
                keyCode: event.keyCode, usage: MacKeyboard.usage(event.keyCode), modifiers: modifiers,
                name: Self.name(event))
            {
                finish(recorded)
            } else {
                refused = true
            }
            return nil
        }
    }

    private func finish(_ recorded: ActionKey) {
        key = recorded
        stop()
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }

    static func name(_ event: NSEvent) -> String {
        let flags = event.modifierFlags
        var name = ""
        if flags.contains(.control) { name += "⌃" }
        if flags.contains(.option) { name += "⌥" }
        if flags.contains(.shift) { name += "⇧" }
        if flags.contains(.command) { name += "⌘" }
        let keys: [UInt16: String] = [
            VirtualKey.returnKey: "⏎", VirtualKey.keypadEnter: "⌤", VirtualKey.tab: "⇥", VirtualKey.space: tr("空格", "Space"),
            VirtualKey.delete: "⌫", VirtualKey.forwardDelete: "⌦", 0x7B: "←", 0x7C: "→", 0x7D: "↓", 0x7E: "↑",
            0x7A: "F1", 0x78: "F2", 0x63: "F3", 0x76: "F4", 0x60: "F5", 0x61: "F6", 0x62: "F7", 0x64: "F8",
            0x65: "F9", 0x6D: "F10", 0x67: "F11", 0x6F: "F12",
        ]
        return name + (keys[event.keyCode] ?? (event.charactersIgnoringModifiers ?? "?").uppercased())
    }
}
