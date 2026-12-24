import AllInOneIMECore
import Carbon
import Foundation

enum EnabledInputSources {
    @MainActor
    static func keyboardInput() -> [EnabledInputSource] {
        let started = Date()
        let list = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource] ?? []
        let sources = list.compactMap(typed)
        let milliseconds = Int(Date().timeIntervalSince(started) * 1000)
        log.notice("enabled input sources read in \(milliseconds) ms")
        return sources
    }

    private static func typed(_ source: TISInputSource) -> EnabledInputSource? {
        let kinds = [kTISTypeKeyboardInputMode, kTISTypeKeyboardInputMethodWithoutModes].map { $0 as String }
        guard let kind = InputSourceRegistrar.string(source, kTISPropertyInputSourceType), kinds.contains(kind),
              let id = InputSourceRegistrar.string(source, kTISPropertyInputSourceID) else { return nil }
        return EnabledInputSource(id: id, mode: InputSourceRegistrar.string(source, kTISPropertyInputModeID),
                                  languages: languages(source))
    }

    private static func languages(_ source: TISInputSource) -> [String] {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else { return [] }
        return Unmanaged<CFArray>.fromOpaque(pointer).takeUnretainedValue() as? [String] ?? []
    }
}
