import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Carbon
import SwiftUI

enum KeyboardLayouts {
    struct Layout: Hashable { let id: String; let name: String }

    static let latin: [Layout] = {
        let filter = [kTISPropertyInputSourceType as String: kTISTypeKeyboardLayout as String,
                      kTISPropertyInputSourceIsASCIICapable as String: true] as CFDictionary
        let sources = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] ?? []
        let layouts = sources.compactMap { source -> Layout? in
            guard let id = InputSourceRegistrar.string(source, kTISPropertyInputSourceID),
                  let name = InputSourceRegistrar.string(source, kTISPropertyLocalizedName) else { return nil }
            return Layout(id: id, name: name)
        }
        return Array(Set(layouts)).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }()
}
