enum HangSuspectsChildSources {
    static var files: [(String, String)] {
        [("HangSuspectsHarness.swift", harness), ("HangSuspectsLegendWay.swift", legend),
         ("HangSuspectsPanelWay.swift", panel), ("HangSuspectsSettingsWay.swift", settings),
         ("HangSuspectsPublishWay.swift", publish), ("HangSuspectsWatchedWay.swift", watched)]
    }

    static let harness = #"""
        import AllInOneIMECore
        import AllInOneIMEMac
        import AppKit
        import Foundation
        import OSLog

        func hangResult(_ key: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
            let said = detail().replacingOccurrences(of: "\n", with: " ⏎ ").replacingOccurrences(of: "\t", with: " ")
            print("\(key)\t\(ok ? "pass" : "fail")\t\(said)")
            fflush(stdout)
        }

        @MainActor @discardableResult
        func hangSpin(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.005)) }
            return done()
        }

        @MainActor func hangInvisibleWindow(_ size: CGSize = CGSize(width: 320, height: 200)) -> NSWindow {
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 80, y: 80), size: size),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            return window
        }

        final class HangBox<Value>: @unchecked Sendable {
            private let lock = NSLock()
            private var stored: Value
            init(_ value: Value) { stored = value }
            var value: Value {
                get { lock.lock(); defer { lock.unlock() }; return stored }
                set { lock.lock(); stored = newValue; lock.unlock() }
            }
            func change(_ body: (inout Value) -> Void) { lock.lock(); body(&stored); lock.unlock() }
        }

        @MainActor @discardableResult
        func hangOnThread(_ name: String, _ body: @escaping @Sendable () -> Void) -> Bool {
            let done = HangBox(false)
            let thread = Thread {
                body()
                done.value = true
            }
            thread.name = name
            thread.start()
            return hangSpin(10) { done.value }
        }

        @MainActor
        enum HangSuspectsHarness {
            static func run(_ arguments: [String]) {
                NSApplication.shared.setActivationPolicy(.accessory)
                UIText.choice = "en"
                switch arguments.first ?? "" {
                case "panel": HangSuspectsPanelWay.run()
                case "settings": HangSuspectsSettingsWay.run()
                case "legend": HangSuspectsLegendWay.run()
                case "publish": HangSuspectsPublishWay.run()
                case "watched": HangSuspectsWatchedWay.run()
                default:
                    hangResult("way", false, "no such way: \(arguments)")
                    exit(2)
                }
                print("DONE")
                fflush(stdout)
                exit(0)
            }

            static func offline() {
                URLProtocol.registerClass(HangSuspectsStub.self)
                APIKeys.keychain = APIKeys.Keychain.inMemory()
            }

            static func pollLog(since: Date, seconds: TimeInterval, until done: ([String]) -> Bool) -> [String] {
                var lines = logged(since: since)
                let deadline = Date().addingTimeInterval(seconds)
                while !done(lines), Date() < deadline {
                    hangSpin(0.5)
                    lines = logged(since: since)
                }
                return lines
            }

            nonisolated static func logged(since: Date) -> [String] {
                do {
                    let store = try OSLogStore(scope: .currentProcessIdentifier)
                    let entries = try store.getEntries(at: store.position(date: since))
                    return entries.compactMap { $0 as? OSLogEntryLog }.map(\.composedMessage)
                } catch {
                    return ["(the log couldn't be read: \(error))"]
                }
            }
        }

        final class HangSuspectsStub: URLProtocol {
            override class func canInit(with request: URLRequest) -> Bool { request.url?.isFileURL != true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                guard let url = request.url else { return }
                print("ASKED \(url.path)")
                fflush(stdout)
                if let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: [:]) {
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                }
                client?.urlProtocol(self, didLoad: Data())
                client?.urlProtocolDidFinishLoading(self)
            }

            override func stopLoading() {}
        }
        """#

    static let legend = #"""
        import AppKit
        import SwiftUI

        @MainActor
        enum HangSuspectsLegendWay {
            static func points(_ path: Path) -> [CGPoint] {
                var all: [CGPoint] = []
                path.forEach { element in
                    switch element {
                    case let .move(to: point), let .line(to: point): all.append(point)
                    case let .quadCurve(to: point, control: control): all += [point, control]
                    case let .curve(to: point, control1: first, control2: second): all += [point, first, second]
                    case .closeSubpath: break
                    }
                }
                return all
            }

            static let sizes: [CGFloat] = [9, 13, 22, 40]
            static let weights: [NSFont.Weight] = [.light, .regular, .semibold]

            static func run() {
                var drawn: [String] = []
                for text in ["", " ", "  "] {
                    for size in sizes {
                        for weight in weights {
                            for onLine in [false, true] {
                                let path = KeyLegend.outline(text, size: size, weight: weight, onLine: onLine)
                                if !path.isEmpty || !points(path).isEmpty {
                                    drawn.append("\"\(text)\" \(size) pt onLine \(onLine): \(points(path).prefix(4)), \(path.boundingRect)")
                                }
                            }
                        }
                    }
                }
                hangResult("r3.noOutlineIsEmpty", drawn.isEmpty, drawn.prefix(6).joined(separator: "; "))

                var wrong: [String] = []
                var drawing = 0
                let texts = ["", " ", "  ", "\u{00A0}", "A", "a", "~", "*", "|", "@", "-", ".", "⌘", "⌥", "⇧", "⌃", "Esc", "Tab", "中"]
                for text in texts {
                    for size in sizes {
                        for weight in weights {
                            for onLine in [false, true] {
                                let path = KeyLegend.outline(text, size: size, weight: weight, onLine: onLine)
                                let named = "\"\(text)\" \(size) pt onLine \(onLine)"
                                let all = points(path)
                                if let bad = all.first(where: { !$0.x.isFinite || !$0.y.isFinite }) {
                                    wrong.append("\(named): point \(bad)")
                                }
                                guard !path.isEmpty else { continue }
                                drawing += 1
                                let box = path.boundingRect
                                if ![box.minX, box.minY, box.width, box.height].allSatisfy(\.isFinite) {
                                    wrong.append("\(named): bounds \(box)")
                                }
                            }
                        }
                    }
                }
                hangResult("r3.everyCoordinateFinite", wrong.isEmpty && drawing > 0,
                           "\(drawing) legends drew; not finite: " + wrong.prefix(6).joined(separator: "; "))
            }
        }
        """#
}
