enum HiddenEditorBoxChild {
    static let source = #"""

@_silgen_name("aio_ax_put_value") func wvPutValue(_ element: UnsafePointer<CChar>, _ attribute: UnsafePointer<CChar>, _ value: CFTypeRef?)

extension WV {
    static func hiddenBox(_ box: String) {
        let element = fieldElement, editor = "native-edit-context"
        func put(classes: String? = nil, characters: Int = 0, value: String = "", caret: Int = 0, size: NSSize = NSSize(width: 480, height: 200)) {
            if let classes { wvPutList(element, "AXDOMClassList", classes) }
            wvPutValue(element, "AXNumberOfCharacters", NSNumber(value: characters))
            wvPutString(element, "AXValue", value)
            wvPutRange(element, "AXSelectedTextRange", caret, 0)
            wvPutFrame(element, 300, 300, size.width, size.height)
        }
        wvTrusted(1)
        wvPutString(appElement, "AXFocusedUIElement", element)
        wvPutPid(element, dock.processIdentifier)
        wvPutString(element, "AXRole", "AXTextArea")
        switch box {
        case "native": put()
        case "page": put(classes: "ProseMirror\nedit-context\nnative-edit")
        case "typed-in": put(classes: "ProseMirror", characters: 5, value: "hello")
        case "editor": put(classes: editor)
        case "editor-with-more-classes": put(classes: "inputarea\n\(editor)\nmonaco-mouse-cursor-text")
        case "editor-of-one-point": put(classes: editor, size: NSSize(width: 1, height: 18))
        case "editor-with-a-blank": put(classes: editor, characters: 1, value: "\n")
        case "editor-caret-further-on": put(classes: editor, caret: 7)
        case "editor-classes-not-told":
            put(classes: editor)
            wvFail(element, "AXDOMClassList", -1)
        default: fail("unknown box \(box)")
        }
        say("empty", FocusedField.tellsEmpty(in: "com.apple.dock").map { "\($0)" } ?? "nothing")
        say("reads", calls().filter { $0.count == 5 && $0[0] == "copy" && $0[1] == element }.map { $0[2] }.joined(separator: ","))
    }
}
"""#
}
