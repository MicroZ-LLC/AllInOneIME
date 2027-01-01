import AllInOneIMECore
import AppKit
import InputMethodKit
import os

let fieldLog = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")

@MainActor
public struct FieldReading {
    public var isTerminal: (String?) -> Bool
    public var secureInputActive: () -> Bool
    public var blocksComposing: (IMKTextInput?) -> Bool
    public var passwordField: () -> Bool?
    public var selectionMayBeUntold: ((IMKTextInput?, _ chromium: Bool) -> Bool)?
    public var chromiumApp: (String?) -> Bool

    public init(isTerminal: @escaping (String?) -> Bool, secureInputActive: @escaping () -> Bool,
                blocksComposing: @escaping (IMKTextInput?) -> Bool = { _ in false }, passwordField: @escaping () -> Bool? = { false },
                selectionMayBeUntold: ((IMKTextInput?, _ chromium: Bool) -> Bool)? = nil,
                chromiumApp: @escaping (String?) -> Bool = { _ in false }) {
        self.isTerminal = isTerminal
        self.secureInputActive = secureInputActive
        self.blocksComposing = blocksComposing
        self.passwordField = passwordField
        self.selectionMayBeUntold = selectionMayBeUntold
        self.chromiumApp = chromiumApp
    }

    nonisolated public static let maxSelection = 50_000

    public func context(in target: IMKTextInput?, wants: (FieldContext) -> FieldContext.Parts) -> FieldContext {
        var context = FieldContext(field: Self.fieldInfo(target, isTerminal: isTerminal))
        while true {
            let missing = wants(context).subtracting(context.read)
            if missing.isEmpty { return context }
            read(missing, of: target, into: &context)
        }
    }

    public func read(_ parts: FieldContext.Parts, of target: IMKTextInput?, into context: inout FieldContext) {
        if parts.contains(.secure) { context.secure = blocksComposing(target) }
        if parts.contains(.passwordField), !context.secure {
            (context.passwordFieldUnknown, context.passwordFieldFollows) = (true, true)
        }
        if parts.contains(.selectedRange) { context.selectedRange = target.flatMap { Self.range($0.selectedRange()) } }
        if parts.contains(.selection) {
            if let read = Self.selection(in: target) {
                fieldLog.notice("selection read (IMK, \(read.text.count) characters)")
                context.selection = Composer.Selection(text: read.text, range: read.range.location..<NSMaxRange(read.range))
            }
            if context.selection.map({ Composer.Selection.isNone($0.text) }) ?? true, let selectionMayBeUntold {
                context.selectionFollows = selectionMayBeUntold(target, chromiumApp(context.field?.app))
            }
        }
        if parts.contains(.beforeCaret) { context.beforeCaret = Self.beforeCaret(in: target) }
        if parts.contains(.text), context.field?.secure != true {
            context.text = FieldTextReading.read(from: target, before: ReplyContext.Limits.fieldBefore, after: ReplyContext.Limits.fieldAfter,
                                                 purpose: "a key (@reply, a snippet's indentation)",
                                                 secureInputActive: secureInputActive, isTerminal: isTerminal)
        }
        context.read.formUnion(parts)
    }

    public func contextAfterPause(in target: IMKTextInput?, id: Int) -> FieldContext {
        var context = FieldContext(read: [.secure], field: Self.fieldInfo(target, isTerminal: isTerminal))
        context.secure = blocksComposing(target) || secureInputActive()
        if !context.secure {
            let told = passwordField()
            context.field?.secure = told == true
            context.passwordFieldUnknown = told == nil
            context.read.insert(.passwordField)
        }
        if !context.secure, context.field?.secure != true {
            context.selectedRange = target.flatMap { Self.range($0.selectedRange()) }
            context.text = InputSession.isForTypedPinyin(reading: id)
                ? typedPinyinText(in: target)
                : id < 0
                ? FieldTextReading.read(from: target, before: ReplyContext.Limits.fieldBefore, after: ReplyContext.Limits.fieldAfter,
                                        purpose: "Code's words", secureInputActive: secureInputActive, isTerminal: isTerminal)
                : FieldTextReading.read(from: target, before: Autocomplete.beforeLimit, after: Autocomplete.afterLimit,
                                        purpose: "autocomplete", secureInputActive: secureInputActive, isTerminal: isTerminal)
            context.read.formUnion([.selectedRange, .text])
        }
        return context
    }

    private func typedPinyinText(in target: IMKTextInput?) -> FieldText? {
        FieldTextReading.read(from: target, before: ReplyContext.Limits.fieldBefore, after: ReplyContext.Limits.fieldAfter,
                              nearCaret: FieldTextReading.toldAroundTheCaret, purpose: "typed pinyin",
                              secureInputActive: secureInputActive, isTerminal: isTerminal)
    }

    nonisolated public static func fieldInfo(_ client: IMKTextInput?, isTerminal: (String?) -> Bool) -> FieldInfo {
        let app = client?.bundleIdentifier()
        return FieldInfo(app: app, terminal: isTerminal(app))
    }

    nonisolated public static func range(_ range: NSRange) -> Range<Int>? {
        guard range.location != NSNotFound, range.length != NSNotFound, range.location >= 0, range.length >= 0,
              range.length <= Int.max - range.location else { return nil }
        return range.location..<range.location + range.length
    }

    nonisolated public static func markedLength(_ client: IMKTextInput) -> Int? {
        let range = client.markedRange()
        return range.location == NSNotFound ? nil : range.length
    }

    nonisolated public static func beforeCaret(in target: IMKTextInput?) -> FieldContext.BeforeCaret {
        guard let target else { return .unknown }
        let caret = target.selectedRange()
        guard caret.location != NSNotFound else {
            fieldLog.debug("before the caret: the field tells no caret")
            return .unknown
        }
        guard caret.length == 0, caret.location > 0 else {
            fieldLog.debug("before the caret: nothing (at \(caret.location, privacy: .public), \(caret.length, privacy: .public) selected)")
            return .nothing
        }
        guard let before = target.attributedSubstring(from: NSRange(location: caret.location - 1, length: 1))?.string else {
            fieldLog.debug("before the caret (at \(caret.location, privacy: .public)): nothing read back")
            return .unknown
        }
        fieldLog.debug("before the caret (at \(caret.location, privacy: .public)): \(Self.kind(of: before), privacy: .public)")
        return .text(before)
    }

    nonisolated static func kind(of text: String) -> String {
        guard let last = text.last, let scalar = last.unicodeScalars.first else { return "nothing" }
        let line = last.isNewline ? ", a line break" : last.isWhitespace ? ", a blank" : ""
        return "\(text.unicodeScalars.count) scalar(s), category \(scalar.properties.generalCategory)\(line)"
    }

    nonisolated public static func selection(in client: IMKTextInput?) -> (text: String, range: NSRange)? {
        guard let client else { return nil }
        let range = client.selectedRange()
        let marked = client.markedRange()
        let markedNow = marked.location != NSNotFound && marked.length > 0
        guard Self.range(range) != nil, range.length > 0, !markedNow else { return nil }
        guard range.length <= maxSelection else {
            fieldLog.notice("selection not read: \(range.length) UTF-16 units, more than \(maxSelection)")
            return nil
        }
        guard let text = client.attributedSubstring(from: range)?.string, !text.isEmpty else { return nil }
        return (text, range)
    }
}

extension FieldTextReading {
    @MainActor
    public static func read(from target: IMKTextInput?, before beforeLimit: Int, after afterLimit: Int, nearCaret: Int? = nil,
                            purpose: String, secureInputActive: () -> Bool, isTerminal: (String?) -> Bool) -> FieldText? {
        guard !secureInputActive(), let target, !isTerminal(target.bundleIdentifier()) else { return nil }
        let signals = Signals(length: target.length(), selected: target.selectedRange(), marked: target.markedRange())
        guard let text = read(signals, before: beforeLimit, after: afterLimit, nearCaret: nearCaret,
                              substring: { target.attributedSubstring(from: $0)?.string }) else {
            let caret = signals.selected.location == NSNotFound ? "none" : String(signals.selected.location)
            fieldLog.notice("field text can't be read for \(purpose, privacy: .public) (length \(signals.length), caret \(caret, privacy: .public))")
            return nil
        }
        fieldLog.notice("field text read for \(purpose, privacy: .public) (\(text.before.count) + \(text.after.count) characters)")
        return text
    }
}
