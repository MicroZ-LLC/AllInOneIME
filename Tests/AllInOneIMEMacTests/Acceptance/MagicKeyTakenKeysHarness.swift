enum MagicKeyTakenKeysHarness {
    static let swift = #"""

extension OnlyOneChild {
    final class Behind: NSWindow {
        var arrived: [String] = []
        var typesThem = true

        override func sendEvent(_ event: NSEvent) {
            switch event.type {
            case .keyDown: arrived.append("key")
            case .flagsChanged: arrived.append("modifiers")
            default: return super.sendEvent(event)
            }
            if typesThem { super.sendEvent(event) }
        }
    }

    struct Stroke {
        var name: String
        var code: UInt16
        var characters = ""
        var flags: NSEvent.ModifierFlags = []
        var isRepeat = false
        var type = NSEvent.EventType.keyDown
    }

    static let symbol = Stroke(name: "symbol", code: 0x12, characters: "!", flags: .shift)
    static let strokes = [
        symbol, Stroke(name: "letter", code: 0x00, characters: "a"), Stroke(name: "combination", code: 0x60, characters: "\u{F708}", flags: [.option, .function]),
        Stroke(name: "command", code: 0x26, characters: "j", flags: .command), Stroke(name: "escape", code: 0x35, characters: "\u{1B}"),
        Stroke(name: "repeat", code: 0x12, characters: "!", flags: .shift, isRepeat: true),
    ]

    static func name(_ heard: [MagicKeyRecorder.State]) -> String {
        heard.map { state in
            switch state {
            case .idle: return "idle"
            case .recording: return "recording"
            case let .character(character): return "character \(character)"
            case let .refused(typed, _): return "refused \(typed)"
            case let .chord(chord): return "combination \(name(chord))"
            case .unseen: return "unseen"
            case .cancelled: return "cancelled"
            }
        }.joined(separator: "|")
    }

    static func behind(_ sidebar: SettingsSidebarModel) -> Behind {
        let window = Behind(contentRect: NSRect(x: 0, y: 0, width: 260, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = NSHostingView(rootView: SettingsSidebarSearch(sidebar: sidebar, submit: {}, move: { _ in .ignored }))
        window.orderBack(nil)
        window.makeKey()
        pump(0.3)
        window.makeFirstResponder(window.contentView.flatMap(textField))
        pump()
        return window
    }

    static func textField(_ view: NSView) -> NSTextField? { (view as? NSTextField) ?? view.subviews.lazy.compactMap(textField).first }

    static func send(_ stroke: Stroke, to window: Behind) -> String {
        guard let event = NSEvent.keyEvent(with: stroke.type, location: .zero, modifierFlags: stroke.flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                           windowNumber: window.windowNumber, context: nil, characters: stroke.characters,
                                           charactersIgnoringModifiers: stroke.characters, isARepeat: stroke.isRepeat, keyCode: stroke.code) else { return "no event" }
        window.arrived = []
        NSApp.postEvent(event, atStart: false)
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline {
            guard let next = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.05), inMode: .default, dequeue: true) else { continue }
            NSApp.sendEvent(next)
            guard next.type == stroke.type, next.keyCode == stroke.code else { continue }
            settle()
            return window.arrived.joined(separator: "|")
        }
        return "the event never came out of the queue"
    }

    static func keys(_ home: URL) throws {
        let sidebar = SettingsSidebarModel(defaults: nil)
        let window = behind(sidebar)
        try search(home, sidebar, window)
        window.typesThem = false
        for stroke in strokes {
            let listener = MagicKeyListener()
            var heard: [MagicKeyRecorder.State] = []
            emit("\(stroke.name).before", send(stroke, to: window))
            listener.start { heard.append($0) }
            emit("\(stroke.name).recording", send(stroke, to: window))
            emit("\(stroke.name).heard", name(heard))
            listener.stop()
            emit("\(stroke.name).stopped", send(stroke, to: window))
            emit("\(stroke.name).heardAfter", name(heard))
        }
        for (name, code, flag) in [("shift", 0x38, .shift), ("control", 0x3B, .control), ("option", 0x3A, .option), ("command", 0x37, .command)]
            as [(String, UInt16, NSEvent.ModifierFlags)] {
            let listener = MagicKeyListener()
            listener.start { _ in }
            emit("\(name).pressed", send(Stroke(name: name, code: code, flags: flag, type: .flagsChanged), to: window))
            emit("\(name).released", send(Stroke(name: name, code: code, type: .flagsChanged), to: window))
            listener.stop()
        }
    }

    static func search(_ home: URL, _ sidebar: SettingsSidebarModel, _ window: Behind) throws {
        let rig = try rig(home, character: "~", chord: nil)
        _ = open(rig)
        rig.tell("search.opened")
        _ = send(Stroke(name: "shift", code: 0x38, flags: .shift, type: .flagsChanged), to: window)
        _ = send(symbol, to: window)
        emit("search.typedWhileRecording", sidebar.query)
        rig.tell("search.recorded")
        sidebar.query = ""
        pump()
        _ = send(symbol, to: window)
        emit("search.typedAfter", sidebar.query)
    }
}
"""#
}
